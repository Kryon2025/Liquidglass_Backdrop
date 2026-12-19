# Liquid Glass 液态玻璃

Class Widgets 2 的液态玻璃主题：小组件卡片呈现真实折射的磨砂玻璃质感 ——
边缘透镜折射、色散彩边、镜面高光与柔和投影；在集显 / 老机器上自动降级。

## 安装

1. 把整个 `liquid_glass` 目录放到 Class Widgets 2 的 `data/themes/` 下：

   ```
   data/themes/liquid_glass/
     cwtheme.json
     preview.png
     ClassWidgets/theme/
       qmldir
       components/
       js/
       shaders/
   ```

2. 重启 Class Widgets 2，打开「设置 → 个性化 → 主题（Themes）」，
   点击「Liquid Glass 液态玻璃」卡片应用。
3. 想恢复默认主题时，在同一位置点再次选择其它主题即可。

开发时可以把主题源码（`themes/liquid_glass`）与测试程序的
`data/themes/liquid_glass` 用 `glass-harness/install_theme.py` 幂等同步：

```bash
python install_theme.py           # 同步
python install_theme.py --check   # 只检查差异，有差异返回 1
```

## 主题规范（与官方文档对齐）

本主题按 Class Widgets 2 主题开发规范组织（参考 `https://cw.rinlit.cn/docs/development/themes`）：

```
liquid_glass/
  cwtheme.json
  preview.png
  ClassWidgets/
    theme/
      qmldir
      components/
      js/
      shaders/
```

`cwtheme.json` 字段：

| 字段 | 值 | 说明 |
| --- | --- | --- |
| `id` | `kryon.liquid_glass` | 唯一标识 |
| `name` | `Liquid Glass 液态玻璃` | 显示名称 |
| `author` | `Kryon` | 作者 |
| `version` | `1.0.0` | 主题版本（PEP 440） |
| `api_version` | `>=2.0.0` | 所需主题 API；当前主程序主题 API 为 2.0.0 |
| `preview` | `preview.png` | 预览图，相对主题根目录 |
| `color` | `#8AB4F8` | 主题强调色 |
| `description` | 中英文描述 | 可选 |

`qmldir` 只列出**实际覆盖**的组件（其余组件自动回落到主程序默认主题）：

```
module ClassWidgets.Theme

Widget 1.0 components/Widget.qml
FloatingWidget 1.0 components/FloatingWidget.qml
ProgressBar 1.0 components/ProgressBar.qml
ProgressRing 1.0 components/ProgressRing.qml
```

兼容性由主程序按 PEP 440 规则校验 `api_version`；不兼容时「个性化」里会标记 Incompatible 并弹出提示。以后主题 API 升级，只需要改这一个字段。

**打包/分发**：把整个 `liquid_glass` 文件夹压缩成 `.zip`（压缩包内顶层是 `liquid_glass/`，其中是 `cwtheme.json`），再把后缀改为 `.cwtheme` 即可在支持导入的版本中通过「设置 → 个性化」导入。

## 画质档位

主题按运行环境自动选择档位，无需手动设置：

| 档位 | 效果 | 说明 |
| --- | --- | --- |
| 0 低 | 半透明渐变 + 描边 | 完全不使用 ShaderEffect，老硬件不卡 |
| 1 中 | 折射 + 高光（简化） | 默认档位 |
| 2 高 | 折射 + 色散彩边 + 镜面高光 + 投影 | 独显 / 高分屏 |

低档位是纯 QML 绘制，任何环境都能用；如果 1/2 档出现掉帧，可以强制降级。

## 可选配置（写在 cwtheme.json 里）

主题的自动画质判定通常不需要调整。想手动覆盖时，直接改主题根目录的
`cwtheme.json`，在 `glass` 字段里写（`glass` 是本主题自己的扩展字段，不属于官方主题规范，缺失时使用默认值，不影响兼容性判定）：

```json
"glass": {
  "quality": "auto",
  "depth": 0.5,
  "frost": 0.3,
  "live": "auto",
  "wallpaper": ""
}
```

- `quality`：`"auto"`（默认）或 `"low"` / `"medium"` / `"high"`。
- `depth`：折射强度倍率，默认 `0.5`（偏轻，背景文字可读）；`1.0` 以上边缘弯折更明显，`0` 关闭透镜位移。
- `frost`：磨砂强度，默认 `0.3`；设 `0` 完全不磨砂、背景最清晰。
- `live`：实时桌面背景。`"auto"`（装了配套插件就开启）/ `"on"` / `"off"`。详见下一节。
- `wallpaper`：自定义折射源图片（`file:///...`）；默认自动读取当前系统壁纸
  （`%APPDATA%/Microsoft/Windows/Themes/TranscodedWallpaper`），失败时退回
  `C:/Windows/Web/Wallpaper/Windows/img*.jpg`，再失败则只用半透明渐变。

改完 `cwtheme.json` 需要重启程序生效。也可以直接改
`ClassWidgets/theme/js/GlassConfig.js` 里的 `manualTier` / `depth` / `frost`。

## 主题设置页（推荐）

安装配套插件后，打开 **设置 → 个性化**，点开下面的 **Liquid Glass Theme** 子项即可进入设置页（与插件列表相同的可展开列表机制），可以在图形界面里实时调整全部参数，
底部有「恢复默认」一键还原。改完立即生效（主题每 250ms 读取一次，无需重启）。

| 设置项 | 说明 |
| --- | --- |
| 画质档位 | 自动 / 低（无着色器）/ 中 / 高 |
| 折射强度 | 0–2，越大边缘弯折越明显 |
| 磨砂强度 | 0–2，0 = 完全通透、背景最清晰 |
| 玻璃白度 | 自动（跟随亮暗主题）或 0–0.6 手动 |
| 实时桌面背景 | 开关；开启时小组件不会出现在截屏/录屏里 |
| 抓取帧率 | 2 / 5 / 10 / 15 / 30 / 60 / 120 帧每秒，或「无限制」（实时背景用，越大越流畅、越耗 CPU；无限制会持续占满一个核心，慎用） |
| 抗锯齿 | 关闭 / 标准 / 高（边缘平滑程度，低端机选关闭） |
| 卡片投影 | 开 / 关 |

设置保存在 `data/configs/plugins/com.kryon.liquidglass_backdrop/settings.json`。
装了插件时，设置页里的值优先于 `cwtheme.json` 的 `glass` 字段。

## 实时桌面背景（可选插件）

默认的折射源是**系统壁纸**。装上配套插件
`com.kryon.liquidglass_backdrop`（本机已安装在测试程序里）后，卡片会折射
**你桌面上真实的内容**——浏览器、PPT、视频窗口……不只是壁纸。

- 插件位置：`data/plugins/com.kryon.liquidglass_backdrop/`
- 原理：给小组件窗口设置 `WDA_EXCLUDEFROMCAPTURE`，然后只抓取「所有卡片并集」
  那一小块屏幕（约 6fps、静止内容会自动跳过），通过 `image://liquidglass`
  图像提供者交给着色器。
- 开关：`cwtheme.json` 里 `glass.live` 设 `"off"` 即可回到壁纸模式（改完重启程序）。

> ⚠ **重要副作用**：实时背景开启期间，Windows 会把小组件窗口排除在所有
> **截屏 / 录屏**之外。也就是说老师用会议软件共享屏幕、或者按 Win+Shift+S
> 截图时，**小组件不会出现在画面里**（本机屏幕上看是正常的）。需要录屏/截图
> 时把 `glass.live` 设为 `"off"`，或干脆不装这个插件。

性能参考（本机 RTX 5060 + 2048x1152）：壁纸模式约 1.0s CPU / 8s，实时模式约
1.3~1.7s CPU / 8s。老机器建议保持 `"off"` 或 `glass.quality: "low"`。

兼容性：需要 Windows 10 2004+；单屏、100% 缩放时最准确，多屏/缩放场景可能有
轻微偏差（插件按主屏区域抓取）。

## 常见问题

- **卡片是纯色不透明 / 看不到折射**：说明已自动降到低档（软件渲染或帧率过低），
  或者壁纸读取失败。可先在 `cwtheme.json` 里把 `glass.quality` 设为 `"high"` 排除自动降级。
- **折射内容和桌面背景没对上**：主题用系统壁纸近似桌面背景；Windows 壁纸为
  「填充（Fill）」且单屏时最准确，多屏 / 平铺 / 居中壁纸会有偏差。
- **老机器卡顿**：默认会自动降档；也可以把 `glass.quality` 固定为 `"low"`，
  或把 `glass.live` 设为 `"off"` 关掉实时背景。
- **截图/录屏里看不到小组件**：这是实时背景插件的副作用，见上一节；
  设 `glass.live: "off"` 即可恢复。
- **卡片边缘有黑边/暗边**：已修复（背景裁切在屏幕边缘会被正确钳制）；
  如果还看到暗边，那是主题自带的投影，可在 `cwtheme.json` 里关掉
  （暂未提供开关，可把 `GlassSurface` 的 `showShadow` 设 false）。

## 说明

- 小组件窗口是全屏透明窗口，卡片背后就是桌面壁纸，所以折射源用壁纸纹理。
- 主题内所有配色都跟随主程序的亮 / 暗主题（`Theme.currentTheme.colors.*`）。
- 主题只覆盖 `ClassWidgets/theme/**`，不修改主程序源码与配置。