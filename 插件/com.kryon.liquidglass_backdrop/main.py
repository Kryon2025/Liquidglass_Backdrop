"""Liquid Glass 实时背景桥（可选插件）。

给「液态玻璃」主题提供**实时桌面背景**纹理：
1. （已停用）旧版通过 SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE) 让小组件窗口不被
   截屏/录屏捕获；这会导致截图工具拍不到小组件，v2.3 起取消该机制以保证小组件可被截图/录屏捕获；
2. 以 8fps 左右用 GDI StretchBlt 抓取小组件所在区域，交给 QML 的
   image://liquidglass/backdrop 图像提供者；
3. 主题通过 context property "DesktopBackdrop" 读取 revision / region，并把每张
   卡片的裁剪矩形 reportRect 回来，插件只抓这些卡片的并集区域（开销很小）。

⚠ 开启实时背景期间，小组件会从所有截屏/录屏中消失（Windows 的机制限制）。
   主题切走或不再上报卡片矩形时，插件会自动恢复窗口的捕获属性。

不装这个插件时，主题照常工作（折射源回退到系统壁纸）。
"""
from __future__ import annotations

import ctypes
import ctypes.wintypes as wt
import datetime
import hashlib
import json
import os
import re
import shutil
import sys
import time
import threading
from pathlib import Path

from ClassWidgets.SDK import CW2Plugin
from PySide6.QtCore import (
    QObject, Property, Signal, Slot, QTimer, QMutex, QMutexLocker, Qt, QSize, QUrl,
)
from PySide6.QtGui import QGuiApplication, QImage
from PySide6.QtQuick import QQuickImageProvider

WDA_NONE = 0x00000000
WDA_EXCLUDEFROMCAPTURE = 0x00000011
SRCCOPY = 0x00CC0020
CAPTUREBLT = 0x40000000
DIB_RGB_COLORS = 0

user32 = ctypes.windll.user32
gdi32 = ctypes.windll.gdi32

user32.SetWindowDisplayAffinity.argtypes = [wt.HWND, wt.DWORD]
user32.SetWindowDisplayAffinity.restype = wt.BOOL
try:
    dwmapi = ctypes.windll.dwmapi
    dwmapi.DwmFlush.restype = ctypes.c_long
except Exception:
    dwmapi = None
user32.GetDC.argtypes = [wt.HWND]
user32.GetDC.restype = wt.HDC
user32.ReleaseDC.argtypes = [wt.HWND, wt.HDC]
user32.ReleaseDC.restype = ctypes.c_int

gdi32.CreateCompatibleDC.argtypes = [wt.HDC]
gdi32.CreateCompatibleDC.restype = wt.HDC
gdi32.DeleteDC.argtypes = [wt.HDC]
gdi32.DeleteDC.restype = wt.BOOL
gdi32.CreateDIBSection.argtypes = [
    wt.HDC, ctypes.c_void_p, wt.UINT, ctypes.POINTER(ctypes.c_void_p),
    wt.HANDLE, wt.DWORD,
]
gdi32.CreateDIBSection.restype = wt.HBITMAP
gdi32.SelectObject.argtypes = [wt.HDC, ctypes.c_void_p]
gdi32.SelectObject.restype = ctypes.c_void_p
gdi32.DeleteObject.argtypes = [ctypes.c_void_p]
gdi32.DeleteObject.restype = wt.BOOL
gdi32.StretchBlt.argtypes = [
    wt.HDC, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
    wt.HDC, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
    wt.DWORD,
]
gdi32.StretchBlt.restype = wt.BOOL


class _BITMAPINFOHEADER(ctypes.Structure):
    _fields_ = [
        ("biSize", wt.DWORD), ("biWidth", wt.LONG), ("biHeight", wt.LONG),
        ("biPlanes", wt.WORD), ("biBitCount", wt.WORD),
        ("biCompression", wt.DWORD), ("biSizeImage", wt.DWORD),
        ("biXPelsPerMeter", wt.LONG), ("biYPelsPerMeter", wt.LONG),
        ("biClrUsed", wt.DWORD), ("biClrImportant", wt.DWORD),
    ]


class _BITMAPINFO(ctypes.Structure):
    _fields_ = [("bmiHeader", _BITMAPINFOHEADER), ("bmiColors", wt.DWORD * 3)]


class _Capturer:
    """Reuses the GDI DC/DIB so 6-8 fps capture stays cheap."""

    def __init__(self):
        self._src_dc = None
        self._mem_dc = None
        self._bitmap = None
        self._bits = ctypes.c_void_p()
        self._size = (0, 0)
        self.capture_ms = 0.0
        self.ticks = 0

    def _ensure(self, dw: int, dh: int):
        if self._size == (dw, dh) and self._bitmap:
            return True
        self._release()
        self._src_dc = user32.GetDC(None)
        if not self._src_dc:
            return False
        self._mem_dc = gdi32.CreateCompatibleDC(self._src_dc)
        bmi = _BITMAPINFO()
        bmi.bmiHeader.biSize = ctypes.sizeof(_BITMAPINFOHEADER)
        bmi.bmiHeader.biWidth = dw
        bmi.bmiHeader.biHeight = -dh
        bmi.bmiHeader.biPlanes = 1
        bmi.bmiHeader.biBitCount = 32
        bmi.bmiHeader.biCompression = 0
        self._bits = ctypes.c_void_p()
        self._bitmap = gdi32.CreateDIBSection(self._mem_dc, ctypes.byref(bmi),
                                              DIB_RGB_COLORS, ctypes.byref(self._bits),
                                              None, 0)
        if not self._bitmap:
            self._release()
            return False
        gdi32.SelectObject(self._mem_dc, self._bitmap)
        self._size = (dw, dh)
        return True

    def capture(self, x: int, y: int, w: int, h: int, scale: float) -> QImage:
        if w <= 0 or h <= 0:
            return QImage()
        dw = max(1, int(round(w * scale)))
        dh = max(1, int(round(h * scale)))
        t0 = time.perf_counter()
        try:
            if not self._ensure(dw, dh):
                return QImage()
            # CAPTUREBLT 必须带上：否则 GDI 抓屏会漏掉 WPS/Office 等带分层/DirectComposition 的窗口，
            # 卡片里会抓到旧壁纸而不是其下方的白色窗口，出现深浅割裂。
            ok = gdi32.StretchBlt(self._mem_dc, 0, 0, dw, dh, self._src_dc,
                                  x, y, w, h, SRCCOPY | CAPTUREBLT)
            if not ok:
                return QImage()
            addr = ctypes.cast(self._bits, ctypes.POINTER(ctypes.c_ubyte))
            raw = ctypes.string_at(addr, dw * dh * 4)
            return QImage(raw, dw, dh, dw * 4, QImage.Format_ARGB32).copy()
        finally:
            self.capture_ms += (time.perf_counter() - t0) * 1000.0
            self.ticks += 1

    def _release(self):
        if self._bitmap:
            gdi32.DeleteObject(self._bitmap)
            self._bitmap = None
        if self._mem_dc:
            gdi32.DeleteDC(self._mem_dc)
            self._mem_dc = None
        if self._src_dc:
            user32.ReleaseDC(None, self._src_dc)
            self._src_dc = None
        self._size = (0, 0)

    def release(self):
        self._release()


class _ScreenshotWatch:
    """全局低级键盘钩子：识别常见截图热键，短暂暂停抓屏让小组件对截图可见。

    不拦截按键（始终 CallNextHookEx）。任何异常都静默降级为不影响主程序。
    覆盖：PrintScreen / Insert、F1（Snipaste/PixPin 默认）、Win+Shift+S、
    Alt+A（QQ/微信截图）、Ctrl+Alt+A（QQ 截图旧热键）等。
    """

    def __init__(self):
        self._lock = threading.Lock()
        self._pause_until = 0.0
        self._thread = None
        self._hook = None
        self._proc = None

    def start(self):
        if self._thread is not None:
            return
        try:
            self._thread = threading.Thread(target=self._run, name="liquidglass-screenshot-watch", daemon=True)
            self._thread.start()
        except Exception:
            self._thread = None

    def request_pause(self, seconds=2.5):
        try:
            with self._lock:
                self._pause_until = max(self._pause_until, time.monotonic() + seconds)
        except Exception:
            pass

    def paused(self):
        try:
            with self._lock:
                return time.monotonic() < self._pause_until
        except Exception:
            return False

    @staticmethod
    def _down(vk):
        try:
            return bool(ctypes.windll.user32.GetAsyncKeyState(vk) & 0x8000)
        except Exception:
            return False

    def _is_screenshot_key(self, vk):
        if vk in (0x2C, 0x2D):       # PrintScreen / Insert
            return True
        if vk == 0x70:               # F1: Snipaste / PixPin
            return True
        if vk == 0x53:               # S with Win+Shift (Windows Snipping Tool)
            if (self._down(0x5B) or self._down(0x5C)) and (self._down(0x10) or self._down(0xA0)):
                return True
        if vk == 0x41:               # A with Alt (QQ/WeChat) or Ctrl+Alt+A
            if self._down(0x12):
                return True
        return False

    def _run(self):
        try:
            from ctypes import wintypes
            LR = ctypes.c_ssize_t
            user32 = ctypes.windll.user32
            HOOKPROC = ctypes.WINFUNCTYPE(LR, ctypes.c_int, ctypes.c_size_t, ctypes.c_size_t)
            user32.SetWindowsHookExW.argtypes = [ctypes.c_int, HOOKPROC, ctypes.c_void_p, wintypes.DWORD]
            user32.SetWindowsHookExW.restype = ctypes.c_void_p
            user32.CallNextHookEx.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_size_t, ctypes.c_size_t]
            user32.CallNextHookEx.restype = LR
            user32.GetMessageW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, wintypes.UINT, wintypes.UINT]
            user32.GetMessageW.restype = ctypes.c_int
            self._proc = HOOKPROC(self._callback)
            # WH_KEYBOARD_LL = 13；hMod=NULL 时当前进程模块即可（低级钩子忽略 hMod）
            self._hook = user32.SetWindowsHookExW(13, self._proc, None, 0)
            if not self._hook:
                return
            msg = wintypes.MSG()
            while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
                user32.TranslateMessage(ctypes.byref(msg))
                user32.DispatchMessageW(ctypes.byref(msg))
        except Exception:
            self._hook = None

    def _callback(self, nCode, wParam, lParam):
        try:
            if nCode >= 0 and int(wParam) in (0x100, 0x104):
                # KBDLLHOOKSTRUCT.vkCode 是结构体第一个 DWORD
                vk = int(ctypes.c_uint32.from_address(int(lParam)).value)
                if self._is_screenshot_key(vk):
                    self.request_pause(2.8 if vk in (0x2C, 0x2D, 0x70) else 1.8)
        except Exception:
            pass
        try:
            return ctypes.windll.user32.CallNextHookEx(None, nCode, ctypes.c_size_t(wParam), ctypes.c_size_t(lParam))
        except Exception:
            return 0

class BackdropProvider(QQuickImageProvider):
    """把最新一帧实时背景发给 QML。"""

    def __init__(self):
        super().__init__(QQuickImageProvider.Image)
        self._image = QImage()
        self._lock = QMutex()
        self.requests = 0

    def update(self, image: QImage):
        with QMutexLocker(self._lock):
            self._image = image

    def requestImage(self, image_id: str, size, requested_size):  # noqa: N802
        with QMutexLocker(self._lock):
            image = self._image
            self.requests += 1
        if image.isNull():
            image = QImage(2, 2, QImage.Format_ARGB32)
            image.fill(0)
        if size is not None:
            size.setWidth(image.width())
            size.setHeight(image.height())
        return image



# ---------------------------------------------------------------------------
# 主题设置（设置页 + 主题运行时共享）
# ---------------------------------------------------------------------------
PLUGIN_ID = "com.kryon.liquidglass_backdrop"
DEFAULTS = {
    "quality": "auto",     # auto / low / medium / high
    "depth": 0.5,          # 折射强度
    "frost": 0.3,          # 磨砂强度
    "whiten": -1.0,        # 玻璃白度；-1 = 由主题按亮/暗自动
    "live": True,          # 实时透明背景（真实 alpha：桌面实时透出，不抓屏、不被截图排除）
    "liveFps": 30,         # 实时背景帧率（0 = 无限制）
    "aa": "standard",      # off / standard / high
    "shadow": False,       # 卡片投影
}
_QUALITY_VALUES = ("auto", "low", "medium", "high")
_AA_VALUES = ("off", "standard", "high")


def _settings_path() -> Path:
    # 插件位于 <root>/data/plugins/<id>/main.py，配置写到 <root>/data/configs/plugins/<id>/
    root = Path(__file__).resolve().parents[2]
    return root / "configs" / "plugins" / PLUGIN_ID / "settings.json"



# ---------------------------------------------------------------------------
# 插件自带的「官网风设置页 + 插件广场」宿主补丁 + 主题文件 集成管理
# ---------------------------------------------------------------------------
PLUGIN_DIR = Path(__file__).resolve().parent
PATCH_VERSION = "0.3.0"
THEME_ID = "kryon.liquid_glass"
THEME_DIR_NAME = "liquid_glass"

# (显示名, 插件内置文件名, 相对主程序目录的宿主文件)
HOST_FILES = (
    ("设置窗口", "Settings.qml", Path("src") / "qml" / "ClassWidgets" / "Windows" / "Settings.qml"),
    ("插件广场", "PluginPlaza.qml", Path("src") / "qml" / "ClassWidgets" / "Windows" / "PluginPlaza.qml"),
    ("搜索页", "Search.qml", Path("src") / "qml" / "ClassWidgets" / "pages" / "plaza" / "Search.qml"),
    ("个性化页", "Personalization.qml", Path("src") / "qml" / "ClassWidgets" / "pages" / "settings" / "Personalization.qml"),
    ("课程表编辑器", "Editor.qml", Path("src") / "qml" / "ClassWidgets" / "Windows" / "Editor.qml"),
    ("更新日志", "WhatsNew.qml", Path("src") / "qml" / "ClassWidgets" / "Windows" / "WhatsNew.qml"),
    ("首页颜色模式", "Home.qml", Path("src") / "qml" / "ClassWidgets" / "pages" / "settings" / "Home.qml"),
    ("通用颜色模式", "GeneralIndex.qml", Path("src") / "qml" / "ClassWidgets" / "pages" / "settings" / "General" / "Index.qml"),
    ("按钮（RinUI）", "Button.qml", Path("RinUI") / "components" / "BasicInput" / "Button.qml"),
    ("圆角按钮（RinUI）", "RoundButton.qml", Path("RinUI") / "components" / "BasicInput" / "RoundButton.qml"),
    ("工具按钮（RinUI）", "ToolButton.qml", Path("RinUI") / "components" / "BasicInput" / "ToolButton.qml"),
)
_PATCH_VERSION_RE = re.compile(rb"@liquidglass-(?:host|settings)-patch\s+(\S+)")


def _sha_norm(data: bytes) -> str:
    return hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest()


class Integrator:
    """管理插件内置的液态玻璃主题文件与官网风宿主 QML 补丁。

    - 补丁读取当前 Settings.qml / PluginPlaza.qml 实际内容，逐文件识别：已应用 /
      未应用（官方原版）/ 可更新（旧版或内容被改）/ 检测到其他修改；应用前自动备份。
    - 主题文件从插件内置的 theme/liquid_glass 安装到 <数据目录>/themes/liquid_glass。
    """

    def __init__(self, app=None, root=None, data_dir=None):
        self._app = app
        self._root_override = Path(root) if root else None
        self._data_dir_override = Path(data_dir) if data_dir else None
        self._applied_this_session = False
        self._message = ""

    # ---- paths ---------------------------------------------------------
    @property
    def root(self) -> Path:
        if self._root_override:
            return self._root_override
        try:
            exe = Path(sys.executable).resolve()
            if exe.name.lower().startswith("class widgets"):
                return exe.parent
        except Exception:
            pass
        try:
            if PLUGIN_DIR.parent.name == "plugins" and PLUGIN_DIR.parent.parent.name == "data":
                return PLUGIN_DIR.parents[2]
        except Exception:
            pass
        try:
            return PLUGIN_DIR.parents[2]
        except Exception:
            return PLUGIN_DIR

    @property
    def data_dir(self) -> Path:
        # 便携版：<程序目录>/data；安装版（无 PORTABLE）：%LOCALAPPDATA%/Class_Widgets_2。
        # 两种情况下插件都位于 <数据目录>/plugins/<id>/，因此可由插件自身位置反推数据目录。
        if self._data_dir_override:
            return self._data_dir_override
        try:
            if PLUGIN_DIR.parent.name == "plugins":
                return PLUGIN_DIR.parents[1]
        except Exception:
            pass
        try:
            local = os.environ.get("LOCALAPPDATA", "")
            candidate = Path(local) / "Class_Widgets_2" if local else None
            if candidate is not None and candidate.is_dir():
                return candidate
        except Exception:
            pass
        return self.root / "data"

    @property
    def backup_dir(self) -> Path:
        return self.data_dir / "configs" / "plugins" / PLUGIN_ID / "backups"

    def _source_path(self, filename: str) -> Path:
        return PLUGIN_DIR / "host_patch" / filename

    # ---- 开源液态玻璃材质模块（shayann07/liquidglass · Apache-2.0）----
    def _glass_module_source(self) -> Path:
        return PLUGIN_DIR / "host_patch" / "LiquidGlass"

    def _glass_module_target(self) -> Path:
        return self.root / "src" / "qml" / "ClassWidgets" / "Windows" / "LiquidGlass"

    def _module_state(self) -> list:
        src = self._glass_module_source()
        if not src.is_dir():
            return ["missing_bundle"]
        dst = self._glass_module_target()
        missing = []
        for item in sorted(src.rglob("*")):
            if not item.is_file():
                continue
            rel = str(item.relative_to(src)).replace("\\", "/")
            out = dst / item.relative_to(src)
            try:
                if out.exists() and _sha_norm(out.read_bytes()) == _sha_norm(item.read_bytes()):
                    continue
            except Exception:
                pass
            missing.append(rel)
        return missing

    def _install_glass_module(self) -> None:
        src = self._glass_module_source()
        dst = self._glass_module_target()
        dst.mkdir(parents=True, exist_ok=True)
        for item in sorted(src.rglob("*")):
            if item.is_file():
                out = dst / item.relative_to(src)
                out.parent.mkdir(parents=True, exist_ok=True)
                out.write_bytes(item.read_bytes())

    def _remove_glass_module(self) -> bool:
        dst = self._glass_module_target()
        if dst.is_dir() and (dst / "SOURCE.txt").exists():
            shutil.rmtree(dst, ignore_errors=True)
            return True
        return False

    @staticmethod
    def _looks_official(data: bytes, filename: str = "") -> bool:
        s = data.replace(b"\r\n", b"\n")
        if filename == "Search.qml":
            # 官方插件广场搜索页：FluentPage + query 属性 + /api/plugins/search
            return (b"FluentPage" in s and b"property string query" in s
                    and b"/api/plugins/search" in s)
        if filename == "Personalization.qml":
            # 官方个性化页：FluentPage + themeCard + modelData._type
            return (b"FluentPage" in s and b"themeCard" in s and b"modelData._type" in s)
        if filename == "Editor.qml":
            return (b"FluentWindow" in s and b"navigationItems:" in s
                    and b'PathManager.qml("pages/editor/' in s)
        if filename == "WhatsNew.qml":
            return b"ApplicationWindow" in s and b"WhatsNewData" in s and b"WindowManager.closeWhatsNew" in s
        if filename == "Home.qml":
            return b"FluentPage" in s and b"contentHeader" in s and b"CWThemeManager" in s and b"Color mode" in s
        if filename == "GeneralIndex.qml":
            return b"FluentPage" in s and b"SettingCard" in s and b'App Theme' in s and b"Theme.setTheme" in s
        if filename in ("Button.qml", "RoundButton.qml", "ToolButton.qml"):
            # 官方 RinUI 按钮组件（未被其它插件改过）
            return b"import QtQuick 2.15" in s and b"import RinUI" not in s and b"@liquidglass-host-patch" not in s and b"Button {" in s
        return (b"FluentWindow" in s and b"navigationItems:" in s
                and (b'PathManager.qml("pages/settings/' in s
                     or b'PathManager.qml("pages/plaza/' in s))

    def _file_status(self, label: str, filename: str, rel: Path) -> dict:
        target = self.root / rel
        source = self._source_path(filename)
        info = {"label": label, "name": filename, "path": str(target),
                "version": PATCH_VERSION, "file_status": "unknown"}
        if not source.exists():
            info.update(file_status="missing_bundle", text="内置补丁缺失")
            return info
        if not target.exists():
            info.update(file_status="missing_file", text="找不到文件")
            return info
        try:
            cur = target.read_bytes()
        except Exception as exc:
            info.update(file_status="error", text="读取失败: %s" % exc)
            return info
        if _sha_norm(cur) == _sha_norm(source.read_bytes()):
            info.update(file_status="applied", text="已应用 v%s" % PATCH_VERSION)
            return info
        m = _PATCH_VERSION_RE.search(cur)
        if m:
            ver = m.group(1).decode("ascii", "ignore")
            info.update(file_status="outdated", found_version=ver,
                        text="旧版/被改动的液态玻璃补丁 v%s" % ver)
        elif self._looks_official(cur, filename):
            info.update(file_status="not_applied", text="官方原版（未应用）")
        else:
            info.update(file_status="conflict", text="检测到其他修改")
        return info

    def patch_status(self) -> dict:
        files = [self._file_status(label, filename, rel) for label, filename, rel in HOST_FILES]
        statuses = [f["file_status"] for f in files]
        module_missing = self._module_state()
        detail = " · ".join("%s：%s" % (f["label"], f["text"]) for f in files)
        info = {"version": PATCH_VERSION, "files": files, "path": files[0]["path"]}
        any_source = all(self._source_path(fn).exists() for _, fn, _ in HOST_FILES)
        any_target = any((self.root / rel).exists() for _, _, rel in HOST_FILES)
        backup_available = any((self.backup_dir / (fn + ".original")).exists() for _, fn, _ in HOST_FILES)
        can_restore = False
        for _, fn, rel in HOST_FILES:
            original = self.backup_dir / (fn + ".original")
            target = self.root / rel
            try:
                if (original.exists() and target.exists()
                        and _PATCH_VERSION_RE.search(target.read_bytes())
                        and _sha_norm(target.read_bytes()) != _sha_norm(original.read_bytes())):
                    can_restore = True
            except Exception:
                pass
        if not any_source:
            info.update(status="missing_bundle", label="插件内置补丁缺失",
                        detail="未找到 host_patch/Settings.qml 或 PluginPlaza.qml，请重新安装完整插件。",
                        can_apply=False, can_restore=can_restore, backup_available=backup_available)
            return info
        if not any_target:
            info.update(status="missing_file", label="找不到主程序窗口文件",
                        detail=detail + "（请确认插件安装在 CW2 的 data/plugins 下）",
                        can_apply=False, can_restore=can_restore, backup_available=backup_available)
            return info
        if all(s == "applied" for s in statuses) and not module_missing:
            status = "applied"
            if self._applied_this_session:
                label = "已应用 v%s（等待重启生效）" % PATCH_VERSION
            else:
                label = "已应用 v%s（生效中）" % PATCH_VERSION
        elif all(s == "applied" for s in statuses) and module_missing:
            status, label = "outdated", "液态玻璃材质文件待更新"
        elif all(s == "not_applied" for s in statuses):
            status, label = "not_applied", "未应用（官方原版）"
        elif any(s in ("missing_bundle", "missing_file", "error") for s in statuses):
            status, label = "partial", "部分文件缺失 / 读取失败"
        elif any(s == "conflict" for s in statuses):
            status, label = "conflict", "检测到其他修改"
        elif any(s == "outdated" for s in statuses):
            status, label = "outdated", "检测到旧版补丁 / 可更新至 v%s" % PATCH_VERSION
        else:
            status, label = "partial", "部分已应用（可应用到全部）"
        info.update(status=status, label=label, detail=detail,
                    can_apply=any((self.root / rel).exists() for _, _, rel in HOST_FILES),
                    applied_this_session=self._applied_this_session)
        info.update(can_restore=can_restore, backup_available=backup_available)
        return info

    def apply_patch(self) -> bool:
        try:
            # 全部源文件/目标文件先检查，避免只写了一半
            for label, filename, rel in HOST_FILES:
                if not self._source_path(filename).exists():
                    self._message = "应用失败：插件缺少 host_patch/%s。" % filename
                    return False
                if not (self.root / rel).exists():
                    self._message = "应用失败：找不到 " + str(self.root / rel)
                    return False
            if not self._glass_module_source().is_dir():
                self._message = "应用失败：插件缺少 host_patch/LiquidGlass 液态玻璃材质模块。"
                return False
            changed = []
            self.backup_dir.mkdir(parents=True, exist_ok=True)
            for label, filename, rel in HOST_FILES:
                source = self._source_path(filename)
                target = self.root / rel
                src_data = source.read_bytes()
                cur = target.read_bytes()
                if _sha_norm(cur) == _sha_norm(src_data):
                    continue
                if not _PATCH_VERSION_RE.search(cur):
                    original = self.backup_dir / (filename + ".original")
                    if not original.exists():
                        original.write_bytes(cur)
                stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
                (self.backup_dir / ("%s.%s.bak" % (filename, stamp))).write_bytes(cur)
                target.write_bytes(src_data)
                changed.append(label)
            module_missing = self._module_state()
            if module_missing and module_missing != ["missing_bundle"]:
                self._install_glass_module()
                changed.append("液态玻璃材质")
            if changed:
                self._applied_this_session = True
                self._message = ("官网风补丁已应用（v%s，更新：%s）。请重启 Class Widgets 2 后生效。"
                                 % (PATCH_VERSION, "、".join(changed)))
            else:
                self._message = "补丁已是最新版本（v%s），无需重复应用。" % PATCH_VERSION
            return True
        except Exception as exc:
            self._message = "应用补丁失败：%s" % exc
            return False

    def restore_patch(self) -> bool:
        try:
            restored = []
            missing_backup = []
            for label, filename, rel in HOST_FILES:
                original = self.backup_dir / (filename + ".original")
                target = self.root / rel
                if not target.exists():
                    continue
                try:
                    cur = target.read_bytes()
                except Exception:
                    continue
                if not _PATCH_VERSION_RE.search(cur):
                    continue
                if not original.exists():
                    missing_backup.append(label)
                    continue
                data = original.read_bytes()
                if _sha_norm(cur) != _sha_norm(data):
                    target.write_bytes(data)
                    restored.append(label)
            removed = self._remove_glass_module()
            if restored or removed:
                self._applied_this_session = True
                parts = []
                if restored:
                    parts.append("已恢复官方原版（%s）" % "、".join(restored))
                if removed:
                    parts.append("已移除液态玻璃透明材质模块")
                self._message = "。".join(parts) + "。请重启 Class Widgets 2 后生效。"
                return True
            if missing_backup:
                self._message = "恢复失败：缺少官方原版备份（%s）。" % "、".join(missing_backup)
                return False
            self._message = "当前已经是官方原版窗口文件。"
            return True
        except Exception as exc:
            self._message = "恢复失败：%s" % exc
            return False

    # ---- bundled theme files ------------------------------------------
    @staticmethod
    def _tree_sig(root: Path) -> dict:
        out = {}
        if not root.is_dir():
            return out
        for item in sorted(root.rglob("*")):
            if item.is_file():
                rel = str(item.relative_to(root)).replace("\\", "/")
                out[rel] = hashlib.sha256(item.read_bytes()).hexdigest()
        return out

    def theme_status(self) -> dict:
        src = self._tree_sig(self.theme_source)
        dst = self._tree_sig(self.theme_target)
        active = False
        try:
            tm = getattr(self._app, "theme_manager", None) if self._app is not None else None
            if tm is not None:
                active = str(tm.currentTheme) == THEME_ID
        except Exception:
            pass
        if not src:
            status, label, detail = ("missing_bundle", "插件未内置主题文件", "请重新安装完整插件。")
        elif not dst:
            status, label, detail = ("not_installed", "未安装",
                                     "点击「安装 / 更新主题文件」写入 data/themes/liquid_glass。")
        else:
            missing = [k for k in src if k not in dst]
            diff = [k for k in src if k in dst and dst[k] != src[k]]
            if missing or diff:
                status = "outdated"
                label = "可更新"
                detail = "内置版本比当前已安装版本新：%d 个文件缺失，%d 个文件不同。" % (len(missing), len(diff))
            else:
                status = "installed"
                label = "已安装（%d 个文件，与插件内置版本一致）" % len(src)
                detail = "当前%s液态玻璃主题。" % ("正在使用" if active else "未使用")
        return {"status": status, "label": label, "detail": detail,
                "active": active, "can_install": bool(src),
                "path": str(self.theme_target), "count": len(src)}

    def install_theme(self) -> bool:
        src = self.theme_source
        if not src.is_dir():
            self._message = "安装主题失败：插件缺少内置主题文件。"
            return False
        try:
            dst = self.theme_target
            dst.mkdir(parents=True, exist_ok=True)
            written = 0
            for item in src.rglob("*"):
                if not item.is_file():
                    continue
                out = dst / item.relative_to(src)
                out.parent.mkdir(parents=True, exist_ok=True)
                data = item.read_bytes()
                if not out.exists() or out.read_bytes() != data:
                    out.write_bytes(data)
                    written += 1
            self._message = ("液态玻璃主题文件已安装/更新（写入 %d 个文件）。"
                             "重启 Class Widgets 2 后在 设置 → 个性化 选择 Liquid Glass 液态玻璃。"
                             % written)
            return True
        except Exception as exc:
            self._message = "安装主题失败：%s" % exc
            return False

    def ensure_theme(self):
        """首次加载时：仅当主题尚未安装，自动安装内置主题文件（不改其它主题）。"""
        try:
            if self.theme_status().get("status") == "not_installed":
                self.install_theme()
        except Exception:
            pass

    def activate_theme(self) -> bool:
        if self.theme_status().get("status") != "installed":
            if not self.install_theme():
                return False
        try:
            tm = getattr(self._app, "theme_manager", None)
            if tm is None:
                self._message = "主题文件已安装；请重启后在 设置 → 个性化 选择 Liquid Glass 液态玻璃。"
                return False
            if hasattr(tm, "scan"):
                tm.scan()
            ok = bool(tm.themeChange(THEME_ID))
            if ok:
                self._message = "已切换到 Liquid Glass 液态玻璃主题。"
                # themeChange 只改内存配置，这里立即落盘，避免强制结束进程时丢失主题选择
                self._save_configs()
            else:
                self._message = "未能自动切换；请在 设置 → 个性化 选择 Liquid Glass 液态玻璃。"
            return ok
        except Exception as exc:
            self._message = "自动切换失败：%s；请在 设置 → 个性化 手动选择 Liquid Glass 液态玻璃。" % exc
            return False

    def _save_configs(self):
        try:
            cfg = getattr(self._app, "configs", None)
            if cfg is not None and hasattr(cfg, "save"):
                cfg.save(silent=True)
        except Exception:
            pass

    # ---- 卸载清理 ------------------------------------------------------
    def uninstall_pending(self) -> bool:
        """宿主把卸载记为 pending_operations（重启时执行），这里同时看内存和落盘配置。"""
        try:
            cfg = getattr(self._app, "configs", None)
            if cfg is not None:
                ops = getattr(getattr(cfg, "plugins", None), "pending_operations", None) or []
                for op in ops:
                    try:
                        if (str(op.get("type", "")) == "uninstall"
                                and str(op.get("plugin_id", "")) == PLUGIN_ID):
                            return True
                    except Exception:
                        pass
        except Exception:
            pass
        try:
            raw = json.loads((self.data_dir / "configs" / "configs.json").read_text(encoding="utf-8"))
            ops = ((raw.get("plugins") or {}).get("pending_operations") or [])
            for op in ops:
                try:
                    if (str(op.get("type", "")) == "uninstall"
                            and str(op.get("plugin_id", "")) == PLUGIN_ID):
                        return True
                except Exception:
                    pass
        except Exception:
            pass
        return False

    def cleanup_for_uninstall(self) -> bool:
        """检测到宿主已排队卸载本插件时，恢复宿主原文件并移除内置主题与插件配置。

        注意：普通退出/禁用不会调用本清理（必须在 pending_operations 里看到 uninstall）。
        """
        if not self.uninstall_pending():
            return False
        try:
            cfg = getattr(self._app, "configs", None)
            previous = "com.classwidgets.default"
            try:
                st = json.loads(self._state_path().read_text(encoding="utf-8"))
                if isinstance(st, dict) and st.get("previous_theme"):
                    previous = str(st["previous_theme"])
            except Exception:
                pass
            try:
                if cfg is not None and str(getattr(cfg.preferences, "current_theme", "")) == THEME_ID:
                    cfg.preferences.current_theme = previous
            except Exception:
                pass
            # 只还原仍带本插件补丁标记的文件；没有备份的文件不强行覆盖
            try:
                self.restore_patch()
            except Exception:
                pass
            # 移除内置主题安装目录（只删 liquid_glass）
            try:
                if self.theme_target.exists():
                    shutil.rmtree(self.theme_target, ignore_errors=True)
            except Exception:
                pass
            # 同时从 configs.plugins.configs 中移除本插件条目
            try:
                if cfg is not None:
                    allcfg = getattr(getattr(cfg, "plugins", None), "configs", None)
                    if isinstance(allcfg, dict) and PLUGIN_ID in allcfg:
                        allcfg.pop(PLUGIN_ID, None)
                        cfg.plugins.configs = allcfg
            except Exception:
                pass
            try:
                if cfg is not None and hasattr(cfg, "save"):
                    cfg.save(silent=True)
            except Exception:
                pass
            # 移除插件自己的 settings/state/backups（桌面配置目录）
            try:
                own_cfg = self.data_dir / "configs" / "plugins" / PLUGIN_ID
                if own_cfg.exists():
                    shutil.rmtree(own_cfg, ignore_errors=True)
            except Exception:
                pass
            return True
        except Exception:
            return False

    def get_integration(self) -> dict:
        return {"patch": self.patch_status(), "theme": self.theme_status(),
                "message": self._message}

    # ---- 首次加载后自动激活主题（只做一次） ---------------------------
    @property
    def theme_source(self) -> Path:
        return PLUGIN_DIR / "theme" / "liquid_glass"

    @property
    def theme_target(self) -> Path:
        return self.data_dir / "themes" / "liquid_glass"

    def _state_path(self) -> Path:
        return self.data_dir / "configs" / "plugins" / PLUGIN_ID / "state.json"

    def _read_state(self) -> dict:
        try:
            raw = json.loads(self._state_path().read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                return raw
        except Exception:
            pass
        return {}

    def is_patch_auto_suppressed(self) -> bool:
        """用户主动点过「恢复官方设置页」后，重启时不再自动注入补丁。"""
        return bool(self._read_state().get("patch_auto_suppressed") is True)

    def set_patch_auto_suppressed(self, suppressed: bool):
        try:
            state = self._read_state()
            state["patch_auto_suppressed"] = bool(suppressed)
            self._write_state(state)
        except Exception:
            pass

    def auto_activate_once(self) -> bool:
        """插件导入后第一次运行时，把当前主题自动切到液态玻璃（只执行一次）。

        之后用户若手动换回其它主题，插件不再强行改回去；可在设置页点「启用液态玻璃主题」。"""
        state = {}
        try:
            state = json.loads(self._state_path().read_text(encoding="utf-8"))
            if not isinstance(state, dict):
                state = {}
        except Exception:
            state = {}
        if state.get("theme_auto_activated") is True:
            return False
        try:
            tm = getattr(self._app, "theme_manager", None)
            if tm is not None and str(tm.currentTheme) == THEME_ID:
                state["theme_auto_activated"] = True
                self._write_state(state)
                self._save_configs()
                return False
            try:
                if not state.get("previous_theme") and tm is not None and str(tm.currentTheme) != THEME_ID:
                    state["previous_theme"] = str(tm.currentTheme)
                    self._write_state(state)
            except Exception:
                pass
            ok = self.activate_theme()
            if ok or (tm is not None and str(tm.currentTheme) == THEME_ID):
                state["theme_auto_activated"] = True
                state["theme_auto_activated_at"] = datetime.datetime.now().isoformat(timespec="seconds")
                self._write_state(state)
                return True
        except Exception:
            pass
        return False

    def _write_state(self, state: dict):
        try:
            p = self._state_path()
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8", newline="\n")
        except Exception:
            pass


class SettingsStore(QObject):
    """设置页与小组件 QML 共享的设置对象。"""

    changed = Signal()

    def __init__(self, path: Path, parent=None):
        super().__init__(parent)
        self._path = path
        self._data = dict(DEFAULTS)
        self._load()

    # ---- persistence -------------------------------------------------
    def _load(self):
        try:
            raw = json.loads(self._path.read_text(encoding="utf-8"))
        except Exception:
            return
        if isinstance(raw, dict):
            for key in DEFAULTS:
                if key in raw:
                    self._data[key] = raw[key]
            self._clamp()

    def _save(self):
        try:
            self._path.parent.mkdir(parents=True, exist_ok=True)
            self._path.write_text(
                json.dumps(self._data, ensure_ascii=False, indent=2),
                encoding="utf-8", newline="\n",
            )
        except Exception:
            pass

    def _clamp(self):
        d = self._data
        if d.get("quality") not in _QUALITY_VALUES:
            d["quality"] = "auto"
        if d.get("aa") not in _AA_VALUES:
            d["aa"] = "standard"
        try:
            d["depth"] = max(0.0, min(2.0, float(d.get("depth", 0.5))))
        except Exception:
            d["depth"] = 0.5
        try:
            d["frost"] = max(0.0, min(2.0, float(d.get("frost", 0.3))))
        except Exception:
            d["frost"] = 0.3
        try:
            d["whiten"] = max(-1.0, min(0.6, float(d.get("whiten", -1.0))))
        except Exception:
            d["whiten"] = -1.0
        try:
            d["liveFps"] = max(0, min(240, int(d.get("liveFps", 30))))
        except Exception:
            d["liveFps"] = 30
        d["live"] = bool(d.get("live", True))
        d["shadow"] = bool(d.get("shadow", False))

    # ---- properties for the theme ------------------------------------
    @Property(bool, constant=True)
    def ready(self):
        return True

    @Property(str, notify=changed)
    def quality(self):
        return self._data["quality"]

    @Property(float, notify=changed)
    def depth(self):
        return self._data["depth"]

    @Property(float, notify=changed)
    def frost(self):
        return self._data["frost"]

    @Property(float, notify=changed)
    def whiten(self):
        return self._data["whiten"]

    @Property(bool, notify=changed)
    def live(self):
        return self._data["live"]

    @Property(int, notify=changed)
    def liveFps(self):
        return self._data["liveFps"]

    @Property(str, notify=changed)
    def aa(self):
        return self._data["aa"]

    @Property(bool, notify=changed)
    def shadow(self):
        return self._data["shadow"]

    # ---- settings page API -------------------------------------------
    @Slot(result=str)
    def getJson(self):  # noqa: N802
        return json.dumps(self._data, ensure_ascii=False)

    @Slot(str)
    def applyJson(self, text):  # noqa: N802
        try:
            raw = json.loads(text)
        except Exception:
            return
        if not isinstance(raw, dict):
            return
        for key in DEFAULTS:
            if key in raw:
                self._data[key] = raw[key]
        self._clamp()
        self._save()
        self.changed.emit()

    @Slot()
    def resetDefaults(self):  # noqa: N802
        self._data = dict(DEFAULTS)
        self._save()
        self.changed.emit()


class BackdropBackend(QObject):
    """暴露给 QML 的 context property：DesktopBackdrop。"""

    revisionChanged = Signal()
    regionChanged = Signal()
    readyChanged = Signal()

    def __init__(self, app, settings: SettingsStore, parent=None):
        super().__init__(parent)
        self._app = app
        self._settings = settings
        self._provider = BackdropProvider()
        self._reports: dict[str, tuple[float, float, float, float, float]] = {}
        self._revision = 0
        self._ready = False
        self._affinity = False
        self._region = (0.0, 0.0, 1.0, 1.0)
        self._hwnd = None
        self._scale = 1.0
        self._capturer = _Capturer()
        self._last_sig = None
        # 截图助手：截图热键/截图工具出现时短暂暂停抓屏，让卡片对截图可见。
        self._watch = _ScreenshotWatch()
        self._watch.start()
        self._screenshot_paused = False
        self._watch_timer = QTimer(self)
        self._watch_timer.setInterval(120)
        self._watch_timer.timeout.connect(self._watch_tick)
        self._watch_timer.start()
        self._timer = QTimer(self)
        self._timer.setInterval(self._interval_ms())
        self._timer.timeout.connect(self._tick)
        self._settings.changed.connect(self._apply_settings)
        self._win_timer = QTimer(self)
        self._win_timer.setInterval(300)
        self._win_timer.timeout.connect(self._attach_window)
        self._win_timer.start()

    def _interval_ms(self) -> int:
        try:
            fps = max(0, min(240, int(self._settings.liveFps)))
        except Exception:
            fps = 30
        # 抓屏瞬间需要临时把窗口排除在捕获外（避免抓到自己形成递归），
        # 所以限制最高 15fps，降低排除占空比，让截图工具在绝大多数时刻都能拍到小组件。
        fps = max(1, min(15, fps if fps > 0 else 15))
        return max(1, int(round(1000.0 / fps)))

    def _apply_settings(self):
        self._timer.setInterval(self._interval_ms())

    # ---- properties exposed to QML ------------------------------------
    @Property(int, notify=revisionChanged)
    def revision(self):
        return self._revision

    @Property(bool, notify=readyChanged)
    def ready(self):
        return self._ready

    @Property(float, notify=regionChanged)
    def regionX(self):
        return self._region[0]

    @Property(float, notify=regionChanged)
    def regionY(self):
        return self._region[1]

    @Property(float, notify=regionChanged)
    def regionW(self):
        return self._region[2]

    @Property(float, notify=regionChanged)
    def regionH(self):
        return self._region[3]

    # ---- QML -> Python ------------------------------------------------
    @Slot(str, float, float, float, float)
    def reportRect(self, card_id, x, y, w, h):  # noqa: N802
        if w < 2 or h < 2:
            self._reports.pop(card_id, None)
            return
        self._reports[card_id] = (x, y, w, h, time.monotonic())
        self._ensure_affinity()

    @Slot(str)
    def dropRect(self, card_id):
        self._reports.pop(card_id, None)

    # ---- window / capture --------------------------------------------
    def _root_window(self):
        win = getattr(self._app, "widgets_window", None)
        return getattr(win, "root_window", None)

    def _attach_window(self):
        root = self._root_window()
        if root is None:
            return
        try:
            handle = int(root.winId())
        except Exception:
            return
        if handle:
            self._hwnd = handle
            self._win_timer.stop()

    def _ensure_affinity(self):
        # 实验：保持 WDA_NONE（截图可见），仍用 GDI SRCCOPY 抓屏。
        # 若 SRCCOPY 不包含自身分层窗口，则可同时获得实时折射与截图可见。
        if not self._hwnd:
            self._attach_window()
        if not self._hwnd:
            return
        try:
            user32.SetWindowDisplayAffinity(wt.HWND(self._hwnd), WDA_NONE)
        except Exception:
            pass
        self._affinity = True
        if self._screenshot_paused:
            self._set_ready(False)
            return
        self._set_ready(True)
        if not self._timer.isActive():
            self._timer.start()

    # ---- 截图可见性协调 ------------------------------------------------
    _SHOT_APPS = {
        "snippingtool.exe", "screensketch.exe", "screenclippinghost.exe",
        "snipaste.exe", "pixpin.exe", "sharex.exe", "greenshot.exe",
        "faststone capture.exe", "faststone capture cn.exe", "picpick.exe",
        "hypersnap.exe", "obs64.exe", "obs32.exe", "bandicam.exe", "gyro.exe",
    }

    def _foreground_is_screenshot_tool(self):
        try:
            user32.GetForegroundWindow.restype = ctypes.c_void_p
            hwnd = user32.GetForegroundWindow()
            if not hwnd:
                return False
            pid = wt.DWORD()
            user32.GetWindowThreadProcessId(ctypes.c_void_p(hwnd), ctypes.byref(pid))
            if not pid.value:
                return False
            kernel32 = ctypes.windll.kernel32
            kernel32.OpenProcess.restype = wt.HANDLE
            handle = kernel32.OpenProcess(0x1000, False, pid.value)  # QUERY_LIMITED_INFORMATION
            if not handle:
                return False
            try:
                buf = ctypes.create_unicode_buffer(512)
                size = wt.DWORD(512)
                if not kernel32.QueryFullProcessImageNameW(handle, 0, buf, ctypes.byref(size)):
                    return False
                return Path(buf.value).name.lower() in self._SHOT_APPS
            finally:
                kernel32.CloseHandle(handle)
        except Exception:
            return False

    def _watch_tick(self):
        try:
            active = self._watch.paused() or self._foreground_is_screenshot_tool()
            if active:
                if not self._screenshot_paused:
                    self._screenshot_paused = True
                    try:
                        self._timer.stop()
                        if self._hwnd:
                            user32.SetWindowDisplayAffinity(wt.HWND(self._hwnd), WDA_NONE)
                    except Exception:
                        pass
                    self._set_ready(False)  # 主题回退到不透明壁纸折射（仍有折射且截图可见）
            elif self._screenshot_paused:
                self._screenshot_paused = False
                if self._affinity and self._reports:
                    self._set_ready(True)
                    if not self._timer.isActive():
                        self._timer.start()
        except Exception:
            pass

    def _restore_affinity(self):
        if self._affinity and self._hwnd:
            try:
                user32.SetWindowDisplayAffinity(wt.HWND(self._hwnd), WDA_NONE)
            except Exception:
                pass
        self._affinity = False
        self._set_ready(False)

    def _set_ready(self, value):
        if self._ready != value:
            self._ready = value
            self.readyChanged.emit()

    def _tick(self):
        if not self._affinity:
            self._timer.stop()
            return
        root = self._root_window()
        if root is None or not root.isVisible():
            return
        now = time.monotonic()
        # 丢弃 2 秒没有上报的卡片（组件被移除 / 主题切走）
        for key, entry in list(self._reports.items()):
            if now - entry[4] > 2.0:
                del self._reports[key]
        if not self._reports:
            self._restore_affinity()
            return

        screen = QGuiApplication.primaryScreen()
        dpr = float(screen.devicePixelRatio()) if screen else 1.0
        sw = screen.geometry().width() if screen else 1920
        sh = screen.geometry().height() if screen else 1080

        left = min(e[0] for e in self._reports.values())
        top = min(e[1] for e in self._reports.values())
        right = max(e[0] + e[2] for e in self._reports.values())
        bottom = max(e[1] + e[3] for e in self._reports.values())
        left = max(0, int(left) - 2)
        top = max(0, int(top) - 2)
        right = min(int(sw), int(right) + 2)
        bottom = min(int(sh), int(bottom) + 2)
        w = right - left
        h = bottom - top
        if w < 4 or h < 4:
            return

        if (abs(left - self._region[0]) > 6 or abs(top - self._region[1]) > 6
                or abs(w - self._region[2]) > 6 or abs(h - self._region[3]) > 6):
            self._region = (float(left), float(top), float(w), float(h))
            self.regionChanged.emit()

        # 仅在抓屏的这一小段时间里排除自身窗口，抓完立即恢复 WDA_NONE（截图可见）。
        image = QImage()
        try:
            if self._hwnd:
                user32.SetWindowDisplayAffinity(wt.HWND(self._hwnd), WDA_EXCLUDEFROMCAPTURE)
                if dwmapi is not None:
                    try:
                        dwmapi.DwmFlush()
                    except Exception:
                        pass
            image = self._capturer.capture(int(left * dpr), int(top * dpr),
                                           int(w * dpr), int(h * dpr), self._scale)
        finally:
            if self._hwnd:
                try:
                    user32.SetWindowDisplayAffinity(wt.HWND(self._hwnd), WDA_NONE)
                except Exception:
                    pass
        if image.isNull():
            return
        # Cheap signature: skip texture churn while the backdrop is static
        # (most of the time in a classroom), keep ~6 fps otherwise.
        sig = (int(left), int(top), image.width(), image.height())
        step_x = max(1, image.width() // 8)
        step_y = max(1, image.height() // 4)
        acc = 0
        for gy in range(0, image.height(), step_y):
            for gx in range(0, image.width(), step_x):
                acc = (acc * 131 + image.pixel(gx, gy)) & 0xFFFFFFFF
        sig = sig + (acc,)
        if sig == self._last_sig:
            return
        self._last_sig = sig
        self._provider.update(image)
        self._revision += 1
        self.revisionChanged.emit()

    def shutdown(self):
        self._timer.stop()
        self._win_timer.stop()
        try:
            self._watch_timer.stop()
        except Exception:
            pass
        self._restore_affinity()
        self._capturer.release()


class Plugin(CW2Plugin):
    integrationChanged = Signal()
    def __init__(self, api):
        super().__init__(api)
        self.backend = None
        self.settings = None
        self.integrator = None
        self._uninstall_timer = None

    # 设置页（由主程序「个性化」页加载）通过 PluginBackendBridge 拿到本对象，
    # 这些槽位转发给共享的 SettingsStore。
    @Property(str, constant=True)
    def settingsPageUrl(self):  # noqa: N802
        return QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "settings.qml")).toString()

    @Slot(result=str)
    def getJson(self):  # noqa: N802
        return self.settings.getJson() if self.settings else "{}"

    @Slot(str)
    def applyJson(self, text):  # noqa: N802
        if self.settings:
            self.settings.applyJson(text)

    @Slot()
    def resetDefaults(self):  # noqa: N802
        if self.settings:
            self.settings.resetDefaults()

    # ---- 官网风设置页补丁 / 主题文件 集成 -----------------------------
    @Slot(result=str)
    def integrationJson(self):  # noqa: N802
        if self.integrator is None:
            return "{}"
        try:
            return json.dumps(self.integrator.get_integration(), ensure_ascii=False)
        except Exception as exc:
            return json.dumps({"message": "状态检测失败：%s" % exc}, ensure_ascii=False)

    @Slot(result=bool)
    def applyHostPatch(self):  # noqa: N802
        if self.integrator is None:
            return False
        ok = self.integrator.apply_patch()
        if ok:
            # 用户手动重新应用：重新允许后续自动注入
            self.integrator.set_patch_auto_suppressed(False)
        self.integrationChanged.emit()
        return ok

    @Slot(result=bool)
    def restoreHostPatch(self):  # noqa: N802
        if self.integrator is None:
            return False
        ok = self.integrator.restore_patch()
        if ok:
            # 持久记住用户的选择：重启/再次加载后不再自动打补丁，保持官方原版
            self.integrator.set_patch_auto_suppressed(True)
        self.integrationChanged.emit()
        return ok

    @Slot(result=bool)
    def installThemeFiles(self):  # noqa: N802
        if self.integrator is None:
            return False
        ok = self.integrator.install_theme()
        self.integrationChanged.emit()
        return ok

    @Slot(result=bool)
    def activateLiquidGlass(self):  # noqa: N802
        if self.integrator is None:
            return False
        ok = self.integrator.activate_theme()
        self.integrationChanged.emit()
        return ok

    @Slot()
    def restartHost(self):  # noqa: N802
        try:
            app = getattr(self.api, "_app", None)
            if app is not None and hasattr(app, "restart"):
                QTimer.singleShot(250, app.restart)
        except Exception:
            pass

    def on_load(self):
        # 宿主 CW2Plugin.on_load 会 logger.debug(self.meta)。当 CW2 装在含中文的目录
        # （例如 ...\测试程序\二次插件测试）时，host 构造的 QUrl/Path 元数据在 PySide6
        # repr 时触发 UnicodeDecodeError（utf-8 解码中文路径失败），导致插件被宿主跳过。
        # super().on_load() 里的注册与 set_current_plugin 已在报错前完成，这里仅补齐
        # initialized 信号，让插件继续加载；同时避免整个 on_load 被宿主判定失败。
        try:
            super().on_load()
        except UnicodeDecodeError:
            try:
                self.initialized.emit()
            except Exception:
                pass
        app = getattr(self.api, "_app", None)
        if app is None:
            return
        self.settings = SettingsStore(_settings_path())
        self.backend = BackdropBackend(app, self.settings)
        self.integrator = Integrator(app)
        # 插件首次加载时：若主题尚未安装，自动安装内置主题文件。
        self.integrator.ensure_theme()
        # 安装插件 / 重启加载时自动注入官网风宿主补丁（不自动启用小组件液态玻璃主题）。
        # CW2 先加载插件、后创建窗口，所以安装后重启首次加载即可看到新的官网风界面，无需再点应用/再重启。
        try:
            pst = self.integrator.patch_status()
            # 用户主动恢复官方设置页后持久跳过自动注入（否则重启又被自动打上补丁）
            auto_ok = not self.integrator.is_patch_auto_suppressed()
            if auto_ok and pst.get("status") != "applied" and pst.get("can_apply"):
                if self.integrator.apply_patch():
                    # 此刻窗口尚未创建，补丁会在本次启动立即生效，不应显示“等待重启”。
                    self.integrator._applied_this_session = False
                    self.integrator._message = "官网风补丁已自动应用（v%s）。" % self.integrator.patch_status().get("version", "")
        except Exception:
            pass
        # Beta：仅自动安装缺失的主题文件；不自动切换当前主题（需要用户在设置页手动「启用液态玻璃主题」）。
        # 卸载检测：宿主 uninstallPlugin 先排队 pending_operations，这里轮询到后立即恢复宿主文件、
        # 移除主题目录与插件配置（普通退出/禁用不触发）。
        try:
            self._uninstall_timer = QTimer(self)
            self._uninstall_timer.setInterval(1200)
            self._uninstall_timer.timeout.connect(self._check_uninstall)
            self._uninstall_timer.start()
        except Exception:
            self._uninstall_timer = None
        win = getattr(app, "widgets_window", None)
        engine = getattr(win, "engine", None)
        if engine is not None:
            engine.addImageProvider("liquidglass", self.backend._provider)
            engine.rootContext().setContextProperty("DesktopBackdrop", self.backend)
            engine.rootContext().setContextProperty("LiquidGlassSettings", self.settings)

        # 把设置页注册到「插件设置页」列表：官网风设置页的「插件」下拉里会列出 Liquid Glass Theme
        try:
            self.api.ui.register_settings_page(
                "settings.qml",
                title="Liquid Glass Theme",
                icon="ic_fluent_blur_20_regular",
            )
        except Exception:
            pass

        # 自检：设置 LGW_DUMP=<png 路径> 时，启动后把小组件窗口自身抓成图，
        # 方便确认实时背景已经生效（截屏 API 看不到被排除的窗口）。


        # 开发自检：LGW_SETTINGS_SELFTEST=1 时，模拟设置页写入一组非默认值，
        # 用来验证「设置 → SettingsStore → theme」实时链路。
        if os.environ.get("LGW_SETTINGS_SELFTEST", "") == "1":
            def _selftest():
                try:
                    self.settings.applyJson(
                        '{"live": false, "shadow": true, "depth": 1.2, "frost": 0.0,'
                        ' "aa": "off", "whiten": 0.1, "quality": "auto", "liveFps": 5}')
                except Exception:
                    pass
            QTimer.singleShot(6000, _selftest)

        # 开发自检：LGW_OPEN_SETTINGS=1 时自动打开设置窗口，便于验证「个性化」入口。
        if os.environ.get("LGW_OPEN_SETTINGS", "") == "1":
            def _open_settings():
                try:
                    self.api._app.window_manager.open_settings()
                except Exception:
                    pass
            QTimer.singleShot(4000, _open_settings)

        # 开发自检：LGW_OPEN_PLAZA=1 时自动打开插件广场，便于验证液态玻璃插件广场。
        if os.environ.get("LGW_OPEN_PLAZA", "") == "1":
            def _open_plaza():
                try:
                    self.api._app.window_manager.open_plugin_plaza()
                except Exception:
                    pass
            QTimer.singleShot(4500, _open_plaza)

        # 开发自检：LGW_OPEN_EDITOR=1 时自动打开课程表编辑器，便于验证液态玻璃外壳。
        if os.environ.get("LGW_OPEN_EDITOR", "") == "1":
            def _open_editor():
                try:
                    self.api._app.window_manager.open_editor()
                except Exception:
                    pass
            QTimer.singleShot(5000, _open_editor)

        dump = os.environ.get("LGW_DUMP", "")
        if dump:
            QTimer.singleShot(7000, lambda: self._dump(dump, 1))
            QTimer.singleShot(9500, lambda: self._dump(dump, 2))

    def _check_uninstall(self):
        try:
            if self.integrator is not None and self.integrator.uninstall_pending():
                if self.integrator.cleanup_for_uninstall():
                    if self._uninstall_timer is not None:
                        self._uninstall_timer.stop()
        except Exception:
            pass

    def _auto_activate_theme_once(self):
        try:
            if self.integrator is not None:
                self.integrator.auto_activate_once()
        except Exception:
            pass

    def _dump(self, path: str, index: int):
        root = getattr(getattr(self.api, "_app", None), "widgets_window", None)
        root = getattr(root, "root_window", None)
        if root is None:
            return
        try:
            p = Path(path)
            if index > 1:
                p = p.with_name(p.stem + "_%d" % index + p.suffix)
            root.grabWindow().save(str(p))
            backend = self.backend
            if backend is not None:
                tex = p.with_name(p.stem + "_tex_%d.png" % index)
                with QMutexLocker(backend._provider._lock):
                    backend._provider._image.save(str(tex))
                st = p.with_name(p.stem + "_state_%d.txt" % index)
                st.write_text(
                    "affinity=%r ready=%r revision=%d reports=%d region=%r requests=%d "
                    "capture_ms=%.1f ticks=%d\n"
                    % (backend._affinity, backend._ready, backend._revision,
                       len(backend._reports), backend._region,
                       backend._provider.requests,
                       backend._capturer.capture_ms, backend._capturer.ticks),
                    encoding="utf-8",
                )
        except Exception:
            pass

    def on_unload(self):
        try:
            if self.integrator is not None:
                self.integrator.cleanup_for_uninstall()
        except Exception:
            pass
        if self.backend is not None:
            self.backend.shutdown()
        super().on_unload()