#pragma once

#include "SyncthingReplicant.h"

#include <Application.h>
#include <Path.h>
#include <String.h>

class SyncthingApp : public BApplication {
public:
                        SyncthingApp();
    virtual             ~SyncthingApp();

    virtual void        ReadyToRun();
    virtual void        MessageReceived(BMessage* msg);
    virtual bool        QuitRequested();

private:
    status_t            _StartDaemon();
    void                _StopDaemon();
    void                _InstallReplicant();
    void                _RemoveReplicant();
    void                _PauseResume(bool pause);
    void                _PollDaemonStatus();
    bool                _IsDaemonRunning() const;
    BPath               _DaemonPath() const;
    BPath               _ConfigDir() const;

    thread_id           fDaemonThread;
    pid_t               fDaemonPid;
    bool                fPaused;
    int                 fSyncingFiles;

    static int32        _DaemonWatcher(void* cookie);
};
