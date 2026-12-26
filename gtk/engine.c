/* engine.c: frontend/NBEngineClient.m in C. One connection per engine
   is kept; a server that went away is reconnected (and started). */
#include "engine.h"
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

Seg *
seg_new(const char *reading)
{
  Seg *s = g_new0(Seg, 1);
  s->reading = g_strdup(reading);
  s->cands = g_ptr_array_new_with_free_func(g_free);
  s->form_index = -1;
  return s;
}

void
seg_free(Seg *s)
{
  if (s == NULL)
    return;
  g_free(s->reading);
  g_ptr_array_free(s->cands, TRUE);
  g_free(s);
}

const char *
seg_text(Seg *s)
{
  if (s->index >= 0 && s->index < (int)s->cands->len)
    return g_ptr_array_index(s->cands, s->index);
  return s->reading;
}

int
seg_find(Seg *s, const char *text)
{
  for (guint i = 0; i < s->cands->len; i++)
    if (strcmp(g_ptr_array_index(s->cands, i), text) == 0)
      return (int)i;
  return -1;
}

static char *
program_dir(void)
{
  char *home = g_build_filename(g_get_home_dir(), "Library/NBIME", NULL);
  const char *dirs[] = { home, "/Local/Library/NBIME", "/usr/local/lib/nbime" };
  char *found = NULL;
  for (guint i = 0; i < G_N_ELEMENTS(dirs) && found == NULL; i++)
    {
      char *script = g_build_filename(dirs[i], "bin/nbime-start.sh", NULL);
      if (g_file_test(script, G_FILE_TEST_IS_EXECUTABLE))
	found = g_strdup(dirs[i]);
      g_free(script);
    }
  g_free(home);
  return found ? found : g_strdup("/usr/local/lib/nbime");
}

static gboolean
installed(const char *engine)
{
  char *dir = program_dir();
  char *name = g_strconcat("nbime-", engine, NULL);
  char *path = g_build_filename(dir, "bin", name, NULL);
  gboolean yes = g_file_test(path, G_FILE_TEST_IS_EXECUTABLE);
  g_free(path);
  g_free(name);
  g_free(dir);
  return yes;
}

/* As NBIMESettings() does: anything but azookey is mozc (anthy, before,
   among them), and one that isn't installed gives way to one that is. */
const char *
engine_choice(const char *saved)
{
  gboolean azookey = g_strcmp0(saved, "azookey") == 0;
  if (!installed(azookey ? "azookey" : "mozc") && installed(azookey ? "mozc" : "azookey"))
    azookey = !azookey;
  return azookey ? "azookey" : "mozc";
}

/* No server to talk to: start them (the script starts only those that
   aren't running), at most every 30 s. */
static gboolean
start_servers(void)
{
  static gint64 last;
  gint64 now = g_get_monotonic_time();
  if (last != 0 && now - last < 30 * G_USEC_PER_SEC)
    return FALSE;
  last = now;
  char *dir = program_dir();
  char *script = g_build_filename(dir, "bin/nbime-start.sh", NULL);
  g_free(dir);
  char *argv[] = { "/bin/sh", script, NULL };
  gboolean ok = g_file_test(script, G_FILE_TEST_IS_EXECUTABLE)
    && g_spawn_async(NULL, argv, NULL, G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL,
		     NULL, NULL, NULL, NULL);
  g_free(script);
  return ok;
}

typedef struct {
  char *engine;
  int fd;
  GString *buf;			/* read, not yet returned */
} Conn;

static GPtrArray *conns;

static Conn *
conn_for(const char *engine)
{
  if (conns == NULL)
    conns = g_ptr_array_new();
  for (guint i = 0; i < conns->len; i++)
    {
      Conn *c = g_ptr_array_index(conns, i);
      if (strcmp(c->engine, engine) == 0)
	return c;
    }
  Conn *c = g_new0(Conn, 1);
  c->engine = g_strdup(engine);
  c->fd = -1;
  c->buf = g_string_new(NULL);
  g_ptr_array_add(conns, c);
  return c;
}

static void
drop(Conn *c)
{
  if (c->fd >= 0)
    close(c->fd);
  c->fd = -1;
  g_string_truncate(c->buf, 0);
}

static gboolean
connect_conn(Conn *c)
{
  if (c->fd >= 0)
    return TRUE;
  struct sockaddr_un sa;
  memset(&sa, 0, sizeof sa);
  sa.sun_family = AF_UNIX;
  snprintf(sa.sun_path, sizeof sa.sun_path, "/tmp/nbime-%u/%s.sock",
	   (unsigned)getuid(), c->engine);
  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0)
    return FALSE;
  /* A conversion must never hang the application: 2 s at most. */
  struct timeval tv = { 2, 0 };
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
  setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
#ifdef SO_NOSIGPIPE
  int one = 1;
  setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
#endif
  if (connect(fd, (struct sockaddr *)&sa, sizeof sa) != 0)
    {
      gboolean up = FALSE;
      if (start_servers())
	for (int i = 0; i < 30 && !up; i++)
	  {
	    g_usleep(100000);
	    up = connect(fd, (struct sockaddr *)&sa, sizeof sa) == 0;
	  }
      if (!up)
	{
	  close(fd);
	  return FALSE;
	}
    }
  c->fd = fd;
  return TRUE;
}

static char *
read_line(Conn *c)
{
  for (;;)
    {
      char *nl = memchr(c->buf->str, '\n', c->buf->len);
      if (nl != NULL)
	{
	  char *line = g_strndup(c->buf->str, nl - c->buf->str);
	  g_string_erase(c->buf, 0, nl - c->buf->str + 1);
	  return line;
	}
      char tmp[4096];
      ssize_t r = read(c->fd, tmp, sizeof tmp);
      if (r < 0 && errno == EINTR)
	continue;
      if (r <= 0)
	return NULL;
      g_string_append_len(c->buf, tmp, r);
    }
}

static char *
clean(const char *s)
{
  char *t = g_strdup(s ? s : "");
  for (char *p = t; *p; p++)
    if (*p == '\t' || *p == '\n' || *p == '\r')
      *p = ' ';
  return t;
}

/* Sends one request; returns the reply's body lines, or NULL. */
static GPtrArray *
request(const char *engine, const char *line)
{
  Conn *c = conn_for(engine);
  for (int attempt = 0; attempt < 2; attempt++)
    {
      if (!connect_conn(c))
	return NULL;
      char *req = g_strconcat(line, "\n", NULL);
      size_t len = strlen(req);
      ssize_t w = send(c->fd, req, len, MSG_NOSIGNAL);
      g_free(req);
      if (w != (ssize_t)len)
	{
	  drop(c);		/* the server restarted: try once more */
	  continue;
	}
      char *head = read_line(c);
      if (head == NULL)
	{
	  drop(c);
	  continue;
	}
      if (!g_str_has_prefix(head, "OK\t"))
	{
	  g_free(head);
	  return NULL;
	}
      long n = strtol(head + 3, NULL, 10);
      g_free(head);
      GPtrArray *a = g_ptr_array_new_with_free_func(g_free);
      for (long i = 0; i < n; i++)
	{
	  char *l = read_line(c);
	  if (l == NULL)
	    {
	      drop(c);
	      g_ptr_array_unref(a);
	      return NULL;
	    }
	  g_ptr_array_add(a, l);
	}
      return a;
    }
  return NULL;
}

GPtrArray *
engine_segments(const char *engine, const char *kana, const char *context, int first_length)
{
  char *ctx = clean(context), *k = clean(kana);
  char fixed[16] = "";
  if (first_length > 0)
    snprintf(fixed, sizeof fixed, "%d", first_length);
  char *line = g_strdup_printf("SEGMENT\t%s\t%s\t%s", ctx, k, fixed);
  GPtrArray *lines = request(engine, line);
  g_free(line);
  g_free(ctx);
  g_free(k);
  if (lines == NULL || lines->len == 0)
    {
      if (lines)
	g_ptr_array_unref(lines);
      return NULL;
    }
  GPtrArray *segs = g_ptr_array_new_with_free_func((GDestroyNotify)seg_free);
  for (guint i = 0; i < lines->len; i++)
    {
      char **f = g_strsplit(g_ptr_array_index(lines, i), "\t", -1);
      if (g_strv_length(f) >= 2)
	{
	  Seg *s = seg_new(f[0]);
	  for (int j = 1; f[j] != NULL; j++)
	    g_ptr_array_add(s->cands, g_strdup(f[j]));
	  g_ptr_array_add(segs, s);
	}
      g_strfreev(f);
    }
  g_ptr_array_unref(lines);
  if (segs->len == 0)
    {
      g_ptr_array_unref(segs);
      return NULL;
    }
  return segs;
}

GPtrArray *
engine_candidates(const char *engine, const char *reading, const char *context)
{
  char *ctx = clean(context), *r = clean(reading);
  char *line = g_strdup_printf("CANDIDATES\t%s\t%s", ctx, r);
  GPtrArray *a = request(engine, line);
  g_free(line);
  g_free(ctx);
  g_free(r);
  return a;
}
