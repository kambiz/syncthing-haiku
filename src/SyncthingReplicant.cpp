#include "SyncthingReplicant.h"

#include <Alert.h>
#include <Bitmap.h>
#include <Deskbar.h>
#include <IconUtils.h>
#include <MenuItem.h>
#include <Messenger.h>
#include <NodeInfo.h>
#include <PopUpMenu.h>
#include <Resources.h>
#include <Roster.h>
#include <String.h>
#include <TranslationUtils.h>
#include <cstdio>

// Icon resource IDs (defined in syncthing.rdef)
static const int32 kIconIdle     = 1;
static const int32 kIconSyncing  = 2;
static const int32 kIconPaused   = 3;
static const int32 kIconError    = 4;

static const int kDeskbarIconSize = 16;
static const bigtime_t kPollInterval = 3000000LL; // 3 seconds


SyncthingReplicant::SyncthingReplicant(BRect frame)
    : BView(frame, "Syncthing", B_FOLLOW_NONE,
            B_WILL_DRAW | B_PULSE_NEEDED),
      fIcon(nullptr),
      fPollRunner(nullptr)
{
    memset(&fStatus, 0, sizeof(fStatus));
    SetViewColor(B_TRANSPARENT_COLOR);
}


SyncthingReplicant::SyncthingReplicant(BMessage* archive)
    : BView(archive),
      fIcon(nullptr),
      fPollRunner(nullptr)
{
    memset(&fStatus, 0, sizeof(fStatus));
    SetViewColor(B_TRANSPARENT_COLOR);
}


SyncthingReplicant::~SyncthingReplicant()
{
    delete fPollRunner;
    delete fIcon;
}


SyncthingReplicant*
SyncthingReplicant::Instantiate(BMessage* archive)
{
    if (!validate_instantiation(archive, "SyncthingReplicant"))
        return nullptr;
    return new SyncthingReplicant(archive);
}


status_t
SyncthingReplicant::Archive(BMessage* archive, bool deep) const
{
    BView::Archive(archive, deep);
    archive->AddString("add_on", kAppSignature);
    archive->AddString("class",  "SyncthingReplicant");
    return B_OK;
}


void
SyncthingReplicant::AttachedToWindow()
{
    BView::AttachedToWindow();
    _UpdateIcon();

    // Ask the app for current status every 3 seconds
    BMessage poll(MSG_STATUS_UPDATE);
    fPollRunner = new BMessageRunner(BMessenger(this), &poll, kPollInterval);
}


void
SyncthingReplicant::DetachedFromWindow()
{
    delete fPollRunner;
    fPollRunner = nullptr;
    BView::DetachedFromWindow();
}


void
SyncthingReplicant::Draw(BRect /*updateRect*/)
{
    if (fIcon == nullptr) {
        // Fallback: draw a simple colored circle
        SetHighColor(fStatus.daemonRunning
            ? (fStatus.paused   ? make_color(255, 165,   0, 255)
                                 : make_color( 46, 204, 113, 255))
            : make_color(192, 57,  43, 255));
        BRect b = Bounds();
        FillEllipse(b.InsetByCopy(2, 2));
        return;
    }

    SetDrawingMode(B_OP_ALPHA);
    DrawBitmapAsync(fIcon, BPoint(0, 0));
    SetDrawingMode(B_OP_COPY);
}


void
SyncthingReplicant::MouseDown(BPoint where)
{
    uint32 buttons;
    GetMouse(&where, &buttons);

    if (buttons & B_PRIMARY_MOUSE_BUTTON)
        _OpenWebUI();
    else if (buttons & B_SECONDARY_MOUSE_BUTTON)
        _ShowMenu();
}


void
SyncthingReplicant::MessageReceived(BMessage* msg)
{
    switch (msg->what) {
        case MSG_STATUS_UPDATE:
        {
            // Reply from the app with current SyncStatus
            SyncStatus s;
            if (msg->FindData("status", B_RAW_TYPE,
                              (const void**)&s, nullptr) == B_OK) {
                fStatus = s;
                _UpdateIcon();
                Invalidate();
            } else {
                // App not reachable — daemon may not be running
                _SendToApp(MSG_STATUS_UPDATE);
            }
            break;
        }

        case MSG_OPEN_WEBUI:
            _OpenWebUI();
            break;

        case MSG_PAUSE_SYNCING:
        case MSG_RESUME_SYNCING:
        case MSG_QUIT_DAEMON:
        case MSG_QUIT_APP:
            _SendToApp(msg->what);
            break;

        default:
            BView::MessageReceived(msg);
    }
}


// ── private ──────────────────────────────────────────────────────────────────

void
SyncthingReplicant::_ShowMenu()
{
    BPopUpMenu* menu = new BPopUpMenu("Syncthing", false, false);
    menu->SetAsyncAutoDestruct(true);

    BString title("Syncthing");
    if (!fStatus.daemonRunning)
        title << " (stopped)";
    else if (fStatus.paused)
        title << " (paused)";
    else if (fStatus.syncingFiles > 0) {
        title << " (syncing ";
        title << fStatus.syncingFiles;
        title << " files)";
    } else
        title << " (idle)";

    BMenuItem* header = new BMenuItem(title.String(), nullptr);
    header->SetEnabled(false);
    menu->AddItem(header);
    menu->AddSeparatorItem();

    BMessage* openMsg = new BMessage(MSG_OPEN_WEBUI);
    menu->AddItem(new BMenuItem("Open Web UI", openMsg));
    menu->AddSeparatorItem();

    if (fStatus.daemonRunning) {
        if (fStatus.paused) {
            BMessage* resumeMsg = new BMessage(MSG_RESUME_SYNCING);
            menu->AddItem(new BMenuItem("Resume Syncing", resumeMsg));
        } else {
            BMessage* pauseMsg = new BMessage(MSG_PAUSE_SYNCING);
            menu->AddItem(new BMenuItem("Pause Syncing", pauseMsg));
        }
        menu->AddSeparatorItem();
        BMessage* stopMsg = new BMessage(MSG_QUIT_DAEMON);
        menu->AddItem(new BMenuItem("Stop Daemon", stopMsg));
    }

    BMessage* quitMsg = new BMessage(MSG_QUIT_APP);
    menu->AddItem(new BMenuItem("Quit Syncthing Tray", quitMsg));

    menu->SetTargetForItems(this);

    BPoint click;
    uint32 buttons;
    GetMouse(&click, &buttons);
    ConvertToScreen(&click);
    menu->Go(click, true, true, true);
}


void
SyncthingReplicant::_OpenWebUI()
{
    // SyncThing's default web UI port
    const char* url = "http://127.0.0.1:8384/";
    const char* args[] = { url, nullptr };
    be_roster->Launch("text/html", 1, const_cast<char**>(args));
}


void
SyncthingReplicant::_UpdateIcon()
{
    delete fIcon;
    fIcon = nullptr;

    // Load the correct icon from the add-on (our own executable)
    app_info info;
    if (be_app != nullptr)
        be_app->GetAppInfo(&info);

    BFile file(&info.ref, B_READ_ONLY);
    BResources res;
    if (res.SetTo(&file) != B_OK)
        return;

    int32 iconId = kIconIdle;
    if (!fStatus.daemonRunning)
        iconId = kIconError;
    else if (fStatus.paused)
        iconId = kIconPaused;
    else if (fStatus.syncingFiles > 0)
        iconId = kIconSyncing;

    size_t size;
    const void* data = res.LoadResource(B_VECTOR_ICON_TYPE, iconId, &size);
    if (data == nullptr)
        return;

    fIcon = new BBitmap(
        BRect(0, 0, kDeskbarIconSize - 1, kDeskbarIconSize - 1), B_RGBA32);
    if (BIconUtils::GetVectorIcon(
            static_cast<const uint8*>(data), size, fIcon) != B_OK) {
        delete fIcon;
        fIcon = nullptr;
    }
}


void
SyncthingReplicant::_SendToApp(uint32 what)
{
    BMessenger app = _FindApp();
    if (app.IsValid()) {
        BMessage reply;
        app.SendMessage(what, &reply);
        // If it's a status request, process the reply
        if (what == MSG_STATUS_UPDATE) {
            SyncStatus s;
            if (reply.FindData("status", B_RAW_TYPE,
                               (const void**)&s, nullptr) == B_OK) {
                fStatus = s;
                _UpdateIcon();
                Invalidate();
            }
        }
    }
}


BMessenger
SyncthingReplicant::_FindApp() const
{
    // Locate the running SyncthingApp by its signature
    BMessenger messenger(kAppSignature);
    return messenger;
}
