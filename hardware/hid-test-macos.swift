// Prints key events coming ONLY from the macropad (VID 0x1189 / PID 0x8890).
// Usage: swift hardware/hid-test-macos.swift [seconds]
// Needs "Input Monitoring" permission for the terminal app running it.
import Foundation
import IOKit.hid

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "30") ?? 30
let names: [Int: String] = [
    0x68: "F13 (FAST)", 0x69: "F14 (BALANCED)", 0x6A: "F15 (POWER)",
    0x6B: "F16 (NEW CHAT)", 0x6C: "F17 (STOP)", 0x6D: "F18 (REVIEW)",
    0x6E: "F19 (knob left)", 0x6F: "F20 (knob right)", 0xE1: "Left Shift", 0xE5: "Right Shift",
]

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x1189, kIOHIDProductIDKey: 0x8890] as CFDictionary)
IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
    let element = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(element) == 0x07 else { return }
    let usage = Int(IOHIDElementGetUsage(element))
    guard usage >= 0x04 && usage <= 0xE7 else { return }
    let state = IOHIDValueGetIntegerValue(value) == 1 ? "down" : "up  "
    print("\(state)  usage=0x\(String(usage, radix: 16))  \(names[usage] ?? "OTHER (unexpected)")")
    fflush(stdout)
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if result != kIOReturnSuccess {
    print("Cannot open HID device (0x\(String(result, radix: 16))). Grant Input Monitoring to this terminal.")
    exit(1)
}
let count = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.count ?? 0
print("Listening to \(count) macropad interface(s) for \(Int(seconds))s. Press each key and turn/press the knob.")
fflush(stdout)
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { exit(0) }
CFRunLoopRun()
