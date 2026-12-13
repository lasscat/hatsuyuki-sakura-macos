#include "InputMap.h"

namespace hs {

int MapMacKeyCodeToArtemisKey(unsigned short macKeyCode) {
    switch (macKeyCode) {
        // Confirm / Advance
        case 36:  return kKeyEnter;     // Return
        case 76:  return kKeyEnter;     // Keypad Enter
        case 49:  return kKeySpace;     // Space (MWOFF / hide message box)
        case 6:   return kKeyZ;         // Z (CLICK)

        // Cancel / Menu / Hide UI
        case 53:  return kKeyEscape;    // Escape (MENU / EXIT)
        case 51:  return kKeyBackspace; // Delete / Backspace (MWOFF / EXIT)
        case 7:   return kKeyX;         // X (MWOFF / EXIT)

        // Navigation & Backlog
        case 123: return kKeyLeft;      // Left Arrow (LT / QSAVE)
        case 126: return kKeyUp;        // Up Arrow (UP / BACKLOG)
        case 124: return kKeyRight;     // Right Arrow (RT / QLOAD)
        case 125: return kKeyDown;      // Down Arrow (DW / CLICK)
        case 116: return kKeyPageUp;    // Page Up (BACKLOG)
        case 121: return kKeyPageDown;  // Page Down (CLICK)

        // Function keys F1-F12
        case 122: return kKeyF1;        // F1  (VOICE replay)
        case 120: return kKeyF2;        // F2  (AUTO)
        case 99:  return kKeyF3;        // F3  (SKIP)
        case 118: return kKeyF4;        // F4  (QSAVE)
        case 96:  return kKeyF5;        // F5  (QLOAD)
        case 97:  return kKeyF6;        // F6  (SAVE)
        case 98:  return kKeyF7;        // F7  (LOAD)
        case 100: return kKeyF8;        // F8  (BACKLOG)
        case 101: return kKeyF9;        // F9  (SELBACK)
        case 109: return kKeyF10;       // F10 (CONFIG)
        case 103: return kKeyF11;       // F11 (MWOFF)
        case 111: return kKeyF12;       // F12 (TITLE)

        default:  return 0;
    }
}

} // namespace hs
