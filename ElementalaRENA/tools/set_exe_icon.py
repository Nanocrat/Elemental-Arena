"""Replaces the icon embedded in a Windows exe (the Godot runtime copied as ElementalArena.exe)
with an .ico file, using Windows' own resource API (no third-party tools).

    python tools/set_exe_icon.py build/ElementalArena/ElementalArena.exe icon.ico

The Godot 4.4 exe has one icon group, GODOT_ICON, with icons 1-6: all are removed and the
group is rewritten with the .ico's images (icons 1..n).
"""
import ctypes
import struct
import sys
import time
from ctypes import wintypes

RT_ICON = 3
RT_GROUP_ICON = 14
GROUP_NAME = "GODOT_ICON"
LANG_EN_US = 1033

kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
kernel32.BeginUpdateResourceW.restype = wintypes.HANDLE
kernel32.BeginUpdateResourceW.argtypes = [wintypes.LPCWSTR, wintypes.BOOL]
kernel32.UpdateResourceW.restype = wintypes.BOOL
kernel32.UpdateResourceW.argtypes = [wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, wintypes.WORD, ctypes.c_void_p, wintypes.DWORD]
kernel32.EndUpdateResourceW.restype = wintypes.BOOL
kernel32.EndUpdateResourceW.argtypes = [wintypes.HANDLE, wintypes.BOOL]
kernel32.LoadLibraryExW.restype = wintypes.HMODULE
kernel32.LoadLibraryExW.argtypes = [wintypes.LPCWSTR, wintypes.HANDLE, wintypes.DWORD]
kernel32.FreeLibrary.argtypes = [wintypes.HMODULE]
NAMES_PROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
LANGS_PROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, wintypes.WORD, ctypes.c_void_p)
kernel32.EnumResourceNamesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, NAMES_PROC, ctypes.c_void_p]
kernel32.EnumResourceLanguagesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, LANGS_PROC, ctypes.c_void_p]


def existing_icons(exe: str) -> list[tuple[int, object, int]]:
    """(type, name, language) of every icon and icon-group resource in the exe."""
    module = kernel32.LoadLibraryExW(exe, None, 0x2)  # LOAD_LIBRARY_AS_DATAFILE
    if not module:
        raise OSError(ctypes.get_last_error(), "could not open " + exe)
    found: list[tuple[int, object, int]] = []
    try:
        for res_type in (RT_GROUP_ICON, RT_ICON):
            names: list[object] = []

            def on_name(_module, _type, name, _param):
                names.append(name if name < 0x10000 else ctypes.wstring_at(name))
                return True

            kernel32.EnumResourceNamesW(module, res_type, NAMES_PROC(on_name), None)
            for name in names:
                pointer = ctypes.c_void_p(name) if isinstance(name, int) else ctypes.c_wchar_p(name)

                def on_lang(_module, _type, _name, lang, _param):
                    found.append((res_type, name, lang))
                    return True

                kernel32.EnumResourceLanguagesW(module, res_type, pointer, LANGS_PROC(on_lang), None)
    finally:
        kernel32.FreeLibrary(module)
    return found


def read_ico(path: str) -> list[tuple[bytes, bytes]]:
    """(12-byte directory entry head, image data) for each image in an .ico file."""
    data = open(path, "rb").read()
    _reserved, kind, count = struct.unpack_from("<HHH", data, 0)
    if kind != 1:
        raise ValueError(path + " is not an .ico file")
    images = []
    for index in range(count):
        entry = data[6 + 16 * index: 6 + 16 * (index + 1)]
        size, offset = struct.unpack_from("<II", entry, 8)
        images.append((entry[:12], data[offset: offset + size]))
    return images


def resource_id(name: object) -> ctypes.c_void_p | ctypes.c_wchar_p:
    return ctypes.c_void_p(name) if isinstance(name, int) else ctypes.c_wchar_p(name)


def main(exe: str, ico: str) -> None:
    images = read_ico(ico)
    old = existing_icons(exe)
    language = next((lang for res_type, name, lang in old if res_type == RT_GROUP_ICON), LANG_EN_US)
    handle = kernel32.BeginUpdateResourceW(exe, False)
    if not handle:
        raise OSError(ctypes.get_last_error(), "BeginUpdateResource failed")
    ok = True
    for res_type, name, lang in old:
        ok &= bool(kernel32.UpdateResourceW(handle, res_type, resource_id(name), lang, None, 0))
    group = struct.pack("<HHH", 0, 1, len(images))
    for number, (head, image) in enumerate(images, start=1):
        buffer = ctypes.create_string_buffer(image)
        ok &= bool(kernel32.UpdateResourceW(handle, RT_ICON, ctypes.c_void_p(number), language, buffer, len(image)))
        group += head + struct.pack("<H", number)
    group_buffer = ctypes.create_string_buffer(group)
    ok &= bool(kernel32.UpdateResourceW(handle, RT_GROUP_ICON, ctypes.c_wchar_p(GROUP_NAME), language, group_buffer, len(group)))
    if not kernel32.EndUpdateResourceW(handle, not ok):
        raise OSError(ctypes.get_last_error(), "EndUpdateResource failed")
    if not ok:
        raise OSError("an icon resource could not be written; the exe was left unchanged")
    print(f"{exe}: icon replaced with {len(images)} images from {ico}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    for attempt in range(10):   # a virus scanner may still hold the freshly copied exe
        try:
            main(sys.argv[1], sys.argv[2])
            break
        except OSError:
            if attempt == 9:
                raise
            time.sleep(2.0)
