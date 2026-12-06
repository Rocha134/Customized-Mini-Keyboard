#!/usr/bin/env bash
# Shows whether the macropad (1189:8890) is connected and its HID interfaces.
echo "== HID interfaces of 1189:8890 =="
hidutil list 2>/dev/null | awk 'NR==1 || /0x1189 +0x8890/'
echo; echo "== USB =="
ioreg -p IOUSB -l -w0 | grep -E '"(idVendor|idProduct|bcdDevice|USB Product Name|USB Vendor Name)"' | paste - - - - - | grep -i '4489' || echo "No encontrado"
