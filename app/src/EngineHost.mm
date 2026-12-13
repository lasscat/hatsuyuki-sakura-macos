#define GL_SILENCE_DEPRECATION 1
#import "EngineHost.h"
#import "InputMap.h"

#import <Cocoa/Cocoa.h>

#include "core/engine_context.h"
#include "log/logger.h"
#include "render/compositor.h"
#include "render/gles2_headers.h"
#include "script/asb_parser.h"
#include "script/dialog_request.h"
#include "script/lua_engine.h"
#include "util/snapshot_image.h"

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>

namespace hs {

namespace {

bool WriteSnapshotFile(const std::string &path, const std::vector<uint8_t> &png) {
    const int fd = ::open(path.c_str(), O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0) return false;
    size_t offset = 0;
    while (offset < png.size()) {
        const ssize_t n = ::write(fd, png.data() + offset, png.size() - offset);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) {
            const int saved = errno;
            ::close(fd);
            errno = saved;
            return false;
        }
        offset += static_cast<size_t>(n);
    }
    return ::close(fd) == 0;
}

} // namespace

EngineHost::EngineHost() = default;

EngineHost::~EngineHost() {
    Shutdown();
}

void EngineHost::ConfigureAutomation(const LaunchOptions &opts) {
    exit_at_frame_ = opts.exit_at_frame;
    scripted_taps_ = opts.scripted_taps;
    scripted_keys_ = opts.scripted_keys;
    snapshot_queue_ = opts.scripted_snapshots;
    snapshot_requests_ = opts.scripted_snapshots;
}

bool EngineHost::Open(const std::string &game_path, const std::string &os_id,
                      const std::string &save_dir) {
    Shutdown();
    ctx_ = std::make_unique<artc::EngineContext>();
    if (!ctx_->Open(game_path, os_id, {}, save_dir)) {
        ctx_.reset();
        return false;
    }
    stage_w_ = ctx_->stageW();
    stage_h_ = ctx_->stageH();
    drawn_rev_ = ~0ull;
    force_redraw_ = true;
    exit_requested_ = false;
    exit_code_ = 0;
    frame_index_ = 0;
    completed_frame_ = 0;
    clock_paused_ = false;
    audio_paused_ = false;
    artc::Log(artc::kLogInfo,
              "app host: opened stage=" + std::to_string(stage_w_) + "x" +
                  std::to_string(stage_h_) + " save_dir=" + save_dir);
    return true;
}

void EngineHost::Shutdown() {
    if (ctx_) {
        ctx_->Shutdown();
        ctx_.reset();
    }
    booted_ = false;
    drawn_rev_ = ~0ull;
    force_redraw_ = true;
    clock_paused_ = false;
    audio_paused_ = false;
    {
        std::lock_guard<std::mutex> lk(input_mutex_);
        events_.clear();
    }
}

bool EngineHost::Boot() {
    if (!ctx_ || !ctx_->Start()) return false;

    ctx_->lua().SetDialogHandler([this](artc::DialogRequest &req) -> bool {
        dialog_open_ = true;
        bool accepted = false;
        @autoreleasepool {
            NSAlert *alert = [[NSAlert alloc] init];
            NSString *title = req.title.empty()
                                  ? @"Hatsuyuki Sakura"
                                  : [NSString stringWithUTF8String:req.title.c_str()];
            alert.messageText = title ?: @"Hatsuyuki Sakura";
            if (!req.message.empty()) {
                NSString *msg = [NSString stringWithUTF8String:req.message.c_str()];
                if (msg) alert.informativeText = msg;
            }
            if (req.has_input) {
                [alert addButtonWithTitle:@"OK"];
                [alert addButtonWithTitle:@"Cancel"];
                NSTextField *field =
                    [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 280, 24)];
                if (!req.text.empty()) {
                    NSString *initial = [NSString stringWithUTF8String:req.text.c_str()];
                    if (initial) field.stringValue = initial;
                }
                [alert setAccessoryView:field];
                [alert.window setInitialFirstResponder:field];
                if ([alert runModal] == NSAlertFirstButtonReturn) {
                    accepted = true;
                    std::string s = field.stringValue ? [field.stringValue UTF8String] : "";
                    if (req.textfieldsize > 0 &&
                        s.size() > static_cast<size_t>(req.textfieldsize)) {
                        s.resize(static_cast<size_t>(req.textfieldsize));
                    }
                    req.text = s;
                }
            } else if (req.has_result) {
                [alert addButtonWithTitle:@"OK"];
                [alert addButtonWithTitle:@"Cancel"];
                accepted = ([alert runModal] == NSAlertFirstButtonReturn);
            } else {
                [alert addButtonWithTitle:@"OK"];
                [alert runModal];
                accepted = true;
            }
        }
        req.accepted = accepted;
        dialog_open_ = false;
        force_redraw_ = true;
        return accepted;
    });

    if (!ctx_->BootFramework()) return false;
    booted_ = true;
    force_redraw_ = true;
    return true;
}

void EngineHost::Enqueue(const RawInput &ev) {
    std::lock_guard<std::mutex> lk(input_mutex_);
    events_.push_back(ev);
    if (events_.size() > 512) events_.pop_front();
}

void EngineHost::Pointer(float x, float y, bool move, bool down) {
    RawInput ev;
    ev.kind = RawInput::Kind::Pointer;
    ev.x = x;
    ev.y = y;
    ev.is_move = move;
    ev.down = down;
    ev.key = kKeyLeftClick;
    Enqueue(ev);
}

void EngineHost::MovePointer(float x, float y) {
    Pointer(x, y, true, false);
}

void EngineHost::Key(int key, bool down) {
    if (key <= 0) return;
    RawInput ev;
    ev.kind = RawInput::Kind::Key;
    ev.key = key;
    ev.down = down;
    Enqueue(ev);
}

void EngineHost::KeyPulse(int key) {
    if (key <= 0) return;
    RawInput ev;
    ev.kind = RawInput::Kind::KeyPulse;
    ev.key = key;
    Enqueue(ev);
}

void EngineHost::ReleaseModifierKeys() {
    Key(kKeyCtrl, false);
}

void EngineHost::SetClockPaused(bool paused) {
    if (clock_paused_ == paused) return;
    clock_paused_ = paused;
    if (!ctx_ || !ctx_->Started()) return;
    if (paused) ctx_->lua().PauseClock();
    else ctx_->lua().ResumeClock();
}

void EngineHost::SetAudioPaused(bool paused) {
    if (audio_paused_ == paused) return;
    audio_paused_ = paused;
    if (!ctx_ || !ctx_->Started()) return;
    if (paused) ctx_->lua().PauseAudio();
    else ctx_->lua().ResumeAudio();
}

void EngineHost::MapPoint(float px, float py, float *sx, float *sy) const {
    const float safe_w = std::max(1.0f, pt_w_);
    const float safe_h = std::max(1.0f, pt_h_);
    const float s = std::min(safe_w / stage_w_, safe_h / stage_h_);
    const float vw = stage_w_ * s;
    const float vh = stage_h_ * s;
    const float vx = (safe_w - vw) * 0.5f;
    const float vy = (safe_h - vh) * 0.5f;
    *sx = (vw > 0.0f) ? ((px - vx) / vw * stage_w_) : 0.0f;
    *sy = (vh > 0.0f) ? ((py - vy) / vh * stage_h_) : 0.0f;
}

void EngineHost::DrainInput() {
    std::deque<RawInput> batch;
    {
        std::lock_guard<std::mutex> lk(input_mutex_);
        batch.swap(events_);
    }
    if (!ctx_ || !ctx_->Started()) return;

    artc::LuaEngine *lua = &ctx_->lua();
    int touch = 0;
    bool tapped = false;
    float tap_x = 0.0f, tap_y = 0.0f;

    for (const auto &ev : batch) {
        if (ev.kind == RawInput::Kind::Key) {
            if (ev.down) lua->PushKeyDown(ev.key);
            else lua->PushKeyUp(ev.key);
            continue;
        }
        if (ev.kind == RawInput::Kind::KeyPulse) {
            lua->PushKeyDown(ev.key);
            lua->PushKeyUp(ev.key);
            continue;
        }

        float sx = 0.0f, sy = 0.0f;
        MapPoint(ev.x, ev.y, &sx, &sy);
        if (ev.is_move) {
            lua->SetMousePoint(sx, sy);
            lua->DragMove(sx, sy);
            continue;
        }
        lua->SetMousePoint(sx, sy);
        if (ev.down) {
            lua->PushKeyDown(kKeyLeftClick);
            touch = 1;
            lua->BeginDrag(sx, sy);
        } else {
            lua->PushKeyUp(kKeyLeftClick);
            touch = 0;
            const bool dragging = lua->DragMoved();
            lua->EndDrag();
            if (!dragging) {
                tapped = true;
                tap_x = sx;
                tap_y = sy;
            }
        }
        lua->SetTouchCount(touch);
    }
    if (tapped) lua->ClickAt(tap_x, tap_y);
}

void EngineHost::DrainQueued() {
    if (!ctx_ || !ctx_->Started()) return;
    artc::LuaEngine &lua = ctx_->lua();
    artc::AsbRunner &runner = ctx_->runner();
    while (!lua.IsWaiting() && lua.HasQueuedTag()) {
        std::string name;
        std::vector<std::pair<std::string, std::string>> attrs;
        if (!lua.PopQueuedTag(&name, &attrs)) break;
        if (name == "jump" || name == "call") {
            std::string file, label;
            for (const auto &kv : attrs) {
                if (kv.first == "file") file = kv.second;
                else if (kv.first == "label") label = kv.second;
            }
            if (name == "call") runner.Call(file, label);
            else runner.Jump(file, label);
        } else {
            lua.DispatchTag(name, attrs, false);
        }
    }
}

void EngineHost::Step() {
    if (!ctx_ || !ctx_->Started()) return;
    artc::LuaEngine &lua = ctx_->lua();
    artc::AsbRunner &runner = ctx_->runner();
    if (runner.Loaded() && !runner.Halted() && !lua.IsWaiting()) {
        for (int i = 0; i < 4 && runner.Loaded() && !runner.Halted(); ++i) {
            runner.ExecuteLine(lua);
            DrainQueued();
            if (lua.IsWaiting()) break;
        }
    } else if (!lua.IsWaiting() && lua.HasQueuedTag()) {
        DrainQueued();
    }
}

void EngineHost::Present() {
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_CULL_FACE);
    glViewport(0, 0, static_cast<GLsizei>(fb_w_), static_cast<GLsizei>(fb_h_));
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);

    const float s = std::min(fb_w_ / stage_w_, fb_h_ / stage_h_);
    const int vw = static_cast<int>(std::lround(stage_w_ * s));
    const int vh = static_cast<int>(std::lround(stage_h_ * s));
    const int vx = (static_cast<int>(fb_w_) - vw) / 2;
    const int vy = (static_cast<int>(fb_h_) - vh) / 2;
    glViewport(vx, vy, vw, vh);
    ctx_->compositor().Draw();
}

bool EngineHost::Tick(float backing_w, float backing_h, float points_w, float points_h) {
    if (dialog_open_ || !ctx_) return false;

    if (backing_w != fb_w_ || backing_h != fb_h_) {
        force_redraw_ = true;
    }
    fb_w_ = std::max(1.0f, backing_w);
    fb_h_ = std::max(1.0f, backing_h);
    pt_w_ = std::max(1.0f, points_w);
    pt_h_ = std::max(1.0f, points_h);

    if (ctx_->Started() && ctx_->lua().ConsumeResetRequest()) {
        artc::Log(artc::kLogInfo, "app host: reset requested; rebooting session");
        ctx_->ResetSession();
        booted_ = false;
        drawn_rev_ = ~0ull;
        force_redraw_ = true;
    }
    if (ctx_->Started() && ctx_->lua().ConsumeExitRequest()) {
        artc::Log(artc::kLogInfo, "app host: exit requested by script");
        exit_requested_ = true;
        return false;
    }
    if (!booted_ && !Boot()) {
        exit_code_ = 1;
        exit_requested_ = true;
        return false;
    }

    DrainInput();

    bool presented = false;
    if (ctx_->Started()) {
        ++frame_index_;

        // Optional QA scripted taps (--tap x,y@frame)
        for (auto it = scripted_taps_.begin(); it != scripted_taps_.end();) {
            if (it->frame == frame_index_) {
                artc::Log(artc::kLogInfo,
                          "app host: scripted tap " + std::to_string(static_cast<int>(it->x)) +
                              "," + std::to_string(static_cast<int>(it->y)) + " @" +
                              std::to_string(frame_index_));
                ctx_->lua().SetMousePoint(1.0f, 1.0f);
                ctx_->lua().SetMousePoint(it->x, it->y);
                ctx_->lua().PushKeyDown(kKeyLeftClick);
                ctx_->lua().BeginDrag(it->x, it->y);
                ctx_->lua().PushKeyUp(kKeyLeftClick);
                ctx_->lua().EndDrag();
                ctx_->lua().SetTouchCount(0);
                ctx_->lua().ClickAt(it->x, it->y);
                it = scripted_taps_.erase(it);
            } else {
                ++it;
            }
        }

        // Optional QA scripted key pulses (--key code@frame)
        for (auto it = scripted_keys_.begin(); it != scripted_keys_.end();) {
            if (it->frame == frame_index_) {
                artc::Log(artc::kLogInfo,
                          "app host: scripted key " + std::to_string(it->key) + " @" +
                              std::to_string(frame_index_));
                ctx_->lua().PushKeyDown(it->key);
                ctx_->lua().PushKeyUp(it->key);
                it = scripted_keys_.erase(it);
            } else {
                ++it;
            }
        }

        // Optional QA snapshots (--snapshot out.png@frame)
        for (auto it = snapshot_queue_.begin(); it != snapshot_queue_.end();) {
            if (it->frame == frame_index_) {
                pending_snapshots_.push_back(it->path);
                it = snapshot_queue_.erase(it);
            } else {
                ++it;
            }
        }

        ctx_->lua().RunEnterFrame();
        DrainQueued();
        Step();

        const double now = ctx_->lua().NowMs();
        ctx_->compositor().Update(now);
        const bool animating = ctx_->compositor().PendingAnimationMs(now) > 0 ||
                               ctx_->compositor().TransitionActive() ||
                               ctx_->compositor().PendingTextMs(now) > 0;
        if (force_redraw_ || drawn_rev_ != ctx_->compositor().Revision() || animating) {
            Present();
            drawn_rev_ = ctx_->compositor().Revision();
            force_redraw_ = false;
            presented = true;
        }

        if (!pending_snapshots_.empty()) {
            artc::SnapshotImage image;
            std::vector<uint8_t> png;
            if (!ctx_->compositor().Snapshot(image) ||
                !image.EncodePng(image.width, image.height, png)) {
                artc::Log(artc::kLogError, "app host: snapshot capture/encode failed");
                exit_code_ = 1;
                exit_requested_ = true;
            } else {
                for (const auto &path : pending_snapshots_) {
                    if (!WriteSnapshotFile(path, png)) {
                        artc::Log(artc::kLogError,
                                  "app host: snapshot write failed: " + path + ": " +
                                      std::strerror(errno));
                        exit_code_ = 1;
                        exit_requested_ = true;
                    } else {
                        completed_snapshots_.insert(path);
                        artc::Log(artc::kLogInfo, "app host: snapshot -> " + path);
                    }
                }
            }
            pending_snapshots_.clear();
        }

        ctx_->lua().EndFrame();
        completed_frame_ = frame_index_;
        if (exit_at_frame_ > 0 && frame_index_ >= exit_at_frame_) {
            exit_requested_ = true;
        }
    }
    return presented;
}

void EngineHost::FinishAutomation() {
    if (exit_at_frame_ <= 0 || automation_reported_) return;
    automation_reported_ = true;
    size_t unfinished = 0;
    for (const auto &req : snapshot_requests_) {
        if (completed_snapshots_.count(req.path)) continue;
        ++unfinished;
        artc::Log(artc::kLogError,
                  "app host: unfinished snapshot " + req.path + " @" +
                      std::to_string(req.frame));
    }
    if (completed_frame_ < exit_at_frame_ || unfinished > 0) exit_code_ = 1;
    artc::Log(exit_code_ ? artc::kLogError : artc::kLogInfo,
              "app host: automation completed_frame=" + std::to_string(completed_frame_) +
                  " target_frame=" + std::to_string(exit_at_frame_) +
                  " unfinished_snapshots=" + std::to_string(unfinished) +
                  " exit_code=" + std::to_string(exit_code_));
}

} // namespace hs
