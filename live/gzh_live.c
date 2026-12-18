// gzh_live.dylib - tiny helper loaded into Generals Zero Hour (GeneralsX) at start.
// It lets the Generals ZeroHour Tool read the local player's cash and add cash in
// single-player / skirmish games. Online and LAN games are refused (they would desync).
//
// Talks over a UNIX socket:  ~/Library/Application Support/Generals ZeroHour Tool/live.sock
//   "status\n"      -> "ok <money> <online 0|1>\n"  or "err <reason>\n"
//   "add <n>\n"     -> "ok <money>\n"               or "err <reason>\n"
//
// Engine facts (GeneralsXZH 1.5.0, read from its symbols / machine code):
//   ThePlayerList (PlayerList*), PlayerList::m_local at +0x18 (Player*),
//   Player::m_money (Money) at +0x50, Money::m_money (UInt) at +0x8,
//   Money::deposit(unsigned, bool playSound, bool trackIncome).
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

#define OFF_LOCAL_PLAYER 0x18
#define OFF_PLAYER_MONEY 0x50
#define OFF_MONEY_VALUE  0x08

typedef void (*deposit_fn)(void *money, unsigned amount, int playSound, int trackIncome);

static void **g_player_list;   // &ThePlayerList
static void **g_network;       // &TheNetwork
static deposit_fn g_deposit;

static void *local_money(void) {
    if (!g_player_list || !*g_player_list) return NULL;
    void *player = *(void **)((char *)*g_player_list + OFF_LOCAL_PLAYER);
    if (!player) return NULL;
    return (char *)player + OFF_PLAYER_MONEY;
}

static int online(void) { return g_network && *g_network; }

static void reply(int fd, const char *s) { (void)!write(fd, s, strlen(s)); }

static void handle(int fd, char *line) {
    char out[128];
    void *money = local_money();
    if (!money) { reply(fd, "err nogame\n"); return; }
    unsigned *value = (unsigned *)((char *)money + OFF_MONEY_VALUE);
    if (strncmp(line, "status", 6) == 0) {
        snprintf(out, sizeof out, "ok %u %d\n", *value, online());
        reply(fd, out);
    } else if (strncmp(line, "add ", 4) == 0) {
        if (online()) { reply(fd, "err online\n"); return; }
        long n = strtol(line + 4, NULL, 10);
        if (n <= 0 || n > 1000000) { reply(fd, "err amount\n"); return; }
        if (g_deposit) g_deposit(money, (unsigned)n, 0, 0);
        else *value += (unsigned)n;
        snprintf(out, sizeof out, "ok %u\n", *value);
        reply(fd, out);
    } else {
        reply(fd, "err command\n");
    }
}

static void *server(void *arg) {
    (void)arg;
    const char *home = getenv("HOME");
    if (!home) return NULL;
    char dir[900], path[1000];
    snprintf(dir, sizeof dir, "%s/Library/Application Support/Generals ZeroHour Tool", home);
    mkdir(dir, 0755);
    snprintf(path, sizeof path, "%s/live.sock", dir);
    if (strlen(path) >= sizeof(((struct sockaddr_un *)0)->sun_path)) return NULL;
    unlink(path);
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s < 0) return NULL;
    struct sockaddr_un a = {0};
    a.sun_family = AF_UNIX;
    strcpy(a.sun_path, path);
    if (bind(s, (struct sockaddr *)&a, sizeof a) < 0 || listen(s, 4) < 0) { close(s); return NULL; }
    chmod(path, 0600);
    for (;;) {
        int c = accept(s, NULL, NULL);
        if (c < 0) continue;
        char buf[64] = {0};
        ssize_t n = read(c, buf, sizeof buf - 1);
        if (n > 0) handle(c, buf);
        close(c);
    }
    return NULL;
}

__attribute__((constructor)) static void gzh_live_start(void) {
    // Only inside the game itself, never in run.sh helpers (bash, grep, cp...).
    void *self = dlopen(NULL, RTLD_NOW);
    g_player_list = (void **)dlsym(self, "ThePlayerList");
    if (!g_player_list) return;
    g_network = (void **)dlsym(self, "TheNetwork");
    g_deposit = (deposit_fn)dlsym(self, "_ZN5Money7depositEjbb");
    pthread_t t;
    if (pthread_create(&t, NULL, server, NULL) == 0) pthread_detach(t);
}
