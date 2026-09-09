#pragma once

#include <Bitmap.h>
#include <MessageRunner.h>
#include <View.h>

class BPopUpMenu;

// App signature — must match SyncthingApp.cpp
static const char* kAppSignature = "application/x-vnd.Syncthing-Haiku";

// Messages sent between replicant and app
enum {
    MSG_OPEN_WEBUI       = 'swui',
    MSG_PAUSE_SYNCING    = 'spau',
    MSG_RESUME_SYNCING   = 'sres',
    MSG_QUIT_DAEMON      = 'sqdt',
    MSG_QUIT_APP         = 'sqap',
    MSG_STATUS_UPDATE    = 'sstu',
    MSG_DAEMON_STARTED   = 'sdst',
    MSG_DAEMON_STOPPED   = 'sdsp',
};

struct SyncStatus {
    bool daemonRunning;
    bool paused;
    int  syncingFiles;   // 0 = idle
    char errorMsg[256];  // empty = no error
};

class SyncthingReplicant : public BView {
public:
                        SyncthingReplicant(BRect frame);
                        SyncthingReplicant(BMessage* archive);
    virtual             ~SyncthingReplicant();

    // Archiving — required for Deskbar replicants
    static  SyncthingReplicant* Instantiate(BMessage* archive);
    virtual status_t    Archive(BMessage* archive, bool deep = true) const;

    virtual void        AttachedToWindow();
    virtual void        DetachedFromWindow();
    virtual void        Draw(BRect updateRect);
    virtual void        MouseDown(BPoint where);
    virtual void        MessageReceived(BMessage* msg);

private:
    void                _ShowMenu();
    void                _OpenWebUI();
    void                _UpdateIcon();
    void                _SendToApp(uint32 what);
    BMessenger          _FindApp() const;

    BBitmap*            fIcon;
    SyncStatus          fStatus;
    BMessageRunner*     fPollRunner;  // polls app for status every 3s
};
