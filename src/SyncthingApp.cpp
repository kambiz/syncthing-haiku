#include "SyncthingApp.h"
#include "SyncthingReplicant.h"

#include <Alert.h>
#include <Deskbar.h>
#include <Directory.h>
#include <FindDirectory.h>
#include <Notification.h>
#include <Path.h>
#include <Roster.h>
#include <String.h>

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <signal.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

// JSON parsing is done with a minimal inline helper — avoids a dependency.
// Real build could use nlohmann/json from HaikuPorts instead.
static int _ParseSyncingCount(const char* json)
{
    // Looks for "syncing":{"total":N} in the /rest/db/completion endpoint
    const char* p = strstr(json, "\"needFiles\":");
    if (p == nullptr) return 0;
    p += strlen("\"needFiles\":");
    return atoi(p);
}

static bool _ParsePaused(const char* json)
{
    return strstr(json, "\"paused\":true") != nullptr;
}


SyncthingApp::SyncthingApp()
    : BApplication(kAppSignature),
      fDaemonThread(-1),
      fDaemonPid(-1),
      fPaused(false),
      fSyncingFiles(0)
{
}


SyncthingApp::~SyncthingApp()
{
    _RemoveReplicant();
    _StopDaemon();
}


void
SyncthingApp::ReadyToRun()
{
    status_t err = _StartDaemon();
    if (err != B_OK) {
        BAlert* alert = new BAlert("Syncthing",
            "Could not start the Syncthing daemon.\n"
            "Make sure syncthing is installed at /boot/system/bin/syncthing.",
            "OK", nullptr, nullptr,
            B_WIDTH_AS_USUAL, B_STOP_ALERT);
        alert->Go();
        Quit();
        return;
    }
    _InstallReplicant();
}


void
SyncthingApp::MessageReceived(BMessage* msg)
{
    switch (msg->what) {

        case MSG_STATUS_UPDATE:
        {
            // Replicant is asking for current status — build and reply
            _PollDaemonStatus();

            SyncStatus status;
            status.daemonRunning = _IsDaemonRunning();
            status.paused        = fPaused;
            status.syncingFiles  = fSyncingFiles;
            status.errorMsg[0]   = '\0';

            BMessage reply(B_REPLY);
            reply.AddData("status", B_RAW_TYPE, &status, sizeof(status));
            msg->SendReply(&reply);
            break;
        }

        case MSG_PAUSE_SYNCING:
            _PauseResume(true);
            break;

        case MSG_RESUME_SYNCING:
            _PauseResume(false);
            break;

        case MSG_QUIT_DAEMON:
            _StopDaemon();
            break;

        case MSG_QUIT_APP:
            Quit();
            break;

        default:
            BApplication::MessageReceived(msg);
    }
}


bool
SyncthingApp::QuitRequested()
{
    _RemoveReplicant();
    _StopDaemon();
    return true;
}


// ── private ──────────────────────────────────────────────────────────────────

status_t
SyncthingApp::_StartDaemon()
{
    BPath daemon = _DaemonPath();
    BPath config = _ConfigDir();

    // Verify the binary exists
    struct stat st;
    if (stat(daemon.Path(), &st) != 0)
        return B_ENTRY_NOT_FOUND;

    // Build argv: syncthing --no-browser --home=<configDir>
    BString homeArg("--home=");
    homeArg << config.Path();

    const char* argv[] = {
        daemon.Path(),
        "--no-browser",
        homeArg.String(),
        nullptr
    };

    fDaemonPid = fork();
    if (fDaemonPid < 0)
        return B_ERROR;

    if (fDaemonPid == 0) {
        // Child process
        execv(daemon.Path(), const_cast<char* const*>(argv));
        _exit(1);  // exec failed
    }

    // Parent: spawn a watcher thread so we know when the daemon exits
    fDaemonThread = spawn_thread(_DaemonWatcher, "daemon_watcher",
                                 B_NORMAL_PRIORITY, this);
    resume_thread(fDaemonThread);

    // Brief wait so the daemon can bind its port before we open the UI
    snooze(2000000LL);

    BNotification note(B_INFORMATION_NOTIFICATION);
    note.SetTitle("Syncthing");
    note.SetContent("Syncthing daemon started.");
    note.Send();

    return B_OK;
}


void
SyncthingApp::_StopDaemon()
{
    if (fDaemonPid > 0) {
        kill(fDaemonPid, SIGTERM);
        waitpid(fDaemonPid, nullptr, 0);
        fDaemonPid = -1;
    }
}


void
SyncthingApp::_InstallReplicant()
{
    BDeskbar deskbar;
    if (deskbar.HasItem("Syncthing"))
        return;

    BRect frame(0, 0, 15, 15);  // 16×16 icon
    SyncthingReplicant* view = new SyncthingReplicant(frame);
    deskbar.AddItem(view);
    delete view;
}


void
SyncthingApp::_RemoveReplicant()
{
    BDeskbar deskbar;
    deskbar.RemoveItem("Syncthing");
}


void
SyncthingApp::_PauseResume(bool pause)
{
    // SyncThing REST API: POST /rest/db/pause  or  /rest/db/resume
    const char* endpoint = pause ? "pause" : "resume";
    BString cmd("curl -s -X POST http://127.0.0.1:8384/rest/db/");
    cmd << endpoint;

    // Read API key from config
    BPath keyFile = _ConfigDir();
    keyFile.Append("config.xml");
    FILE* f = fopen(keyFile.Path(), "r");
    if (f != nullptr) {
        char line[512];
        while (fgets(line, sizeof(line), f)) {
            const char* p = strstr(line, "<apikey>");
            if (p) {
                p += strlen("<apikey>");
                char key[128] = {};
                const char* end = strchr(p, '<');
                if (end) {
                    size_t len = (size_t)(end - p);
                    if (len < sizeof(key))
                        memcpy(key, p, len);
                }
                cmd << " -H 'X-API-Key: " << key << "'";
                break;
            }
        }
        fclose(f);
    }

    system(cmd.String());
    fPaused = pause;
}


void
SyncthingApp::_PollDaemonStatus()
{
    if (!_IsDaemonRunning()) {
        fSyncingFiles = 0;
        return;
    }

    // Query completion endpoint — a non-zero needFiles means actively syncing
    FILE* pipe = popen(
        "curl -s http://127.0.0.1:8384/rest/db/completion 2>/dev/null",
        "r");
    if (pipe == nullptr)
        return;

    char buf[4096] = {};
    fread(buf, 1, sizeof(buf) - 1, pipe);
    pclose(pipe);

    fSyncingFiles = _ParseSyncingCount(buf);
    fPaused       = _ParsePaused(buf);
}


bool
SyncthingApp::_IsDaemonRunning() const
{
    if (fDaemonPid <= 0)
        return false;
    return kill(fDaemonPid, 0) == 0;
}


BPath
SyncthingApp::_DaemonPath() const
{
    // HaikuPorts installs binaries under /boot/system/bin
    return BPath("/boot/system/bin/syncthing");
}


BPath
SyncthingApp::_ConfigDir() const
{
    BPath dir;
    find_directory(B_USER_SETTINGS_DIRECTORY, &dir);
    dir.Append("syncthing");

    // Create if it doesn't exist
    BDirectory bdir;
    if (bdir.SetTo(dir.Path()) != B_OK)
        create_directory(dir.Path(), 0755);

    return dir;
}


int32
SyncthingApp::_DaemonWatcher(void* cookie)
{
    SyncthingApp* app = static_cast<SyncthingApp*>(cookie);
    int status;
    waitpid(app->fDaemonPid, &status, 0);
    app->fDaemonPid = -1;

    BNotification note(B_ERROR_NOTIFICATION);
    note.SetTitle("Syncthing");
    note.SetContent("Syncthing daemon stopped unexpectedly.");
    note.Send();

    return 0;
}
