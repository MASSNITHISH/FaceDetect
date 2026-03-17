import struct
import platform

bitness = struct.calcsize("P") * 8
print(f"Python Architecture: {bitness}-bit")
print(f"OS Architecture: {platform.machine()}")

if bitness == 64:
    print("You need to install the **64-bit** version of Microsoft Access Database Engine.")
else:
    print("You need to install the **32-bit** version of Microsoft Access Database Engine.")
