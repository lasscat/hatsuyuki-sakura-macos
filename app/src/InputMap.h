#pragma once

namespace hs {

// Artemis virtual key IDs matching Hatsuyuki Sakura's Windows advkey table
// (csv.advkey.def / setonpush).
constexpr int kKeyLeftClick   = 1;
constexpr int kKeyRightClick  = 2;
constexpr int kKeyMiddleClick = 4;
constexpr int kKeyBackspace   = 8;
constexpr int kKeyEnter       = 13;
constexpr int kKeyCtrl        = 17;
constexpr int kKeyEscape      = 27;
constexpr int kKeySpace       = 32;
constexpr int kKeyPageUp      = 33;
constexpr int kKeyPageDown    = 34;
constexpr int kKeyLeft        = 37;
constexpr int kKeyUp          = 38;
constexpr int kKeyRight       = 39;
constexpr int kKeyDown        = 40;
constexpr int kKeyX           = 88;
constexpr int kKeyZ           = 90;
constexpr int kKeyF1          = 112;
constexpr int kKeyF2          = 113;
constexpr int kKeyF3          = 114;
constexpr int kKeyF4          = 115;
constexpr int kKeyF5          = 116;
constexpr int kKeyF6          = 117;
constexpr int kKeyF7          = 118;
constexpr int kKeyF8          = 119;
constexpr int kKeyF9          = 120;
constexpr int kKeyF10         = 121;
constexpr int kKeyF11         = 122;
constexpr int kKeyF12         = 123;
constexpr int kKeyWheelUp     = 136; // HUP -> BACKLOG
constexpr int kKeyWheelDown   = 137; // HDW -> CLICK / advance

// Maps macOS Carbon/AppKit NSEvent.keyCode to the Artemis virtual key ID (0 if unmapped).
int MapMacKeyCodeToArtemisKey(unsigned short macKeyCode);

} // namespace hs
