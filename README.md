# 满区鼠标 · Manqu Cursor

满区是一只灰发、软绵绵的桌面蠕虫。移动指针时，它会自己追过来；左键轻跳，右键招手。停下来以后会眨眼、等待，闲置超过 8 秒就缩成一团。再次移动鼠标，它会继续跟随。

**原生 macOS 菜单栏应用，适用于 macOS 14 或更新版本（Apple Silicon / Intel）。**

## 下载与使用

- [下载应用及源码 ZIP](../../releases/download/v1.0.0/Manqu-Cursor-macOS-v1.0.zip)
- [观看 17.8 秒效果视频](../../releases/download/v1.0.0/Manqu-Cursor-Demo.mp4)
- [完整发布记录](../../releases/tag/v1.0.0)

解压 ZIP 后打开「满区鼠标.app」，菜单栏会出现满区头像。菜单可切换大小、收起或显示满区、开关点击动效和退出。默认保留系统鼠标箭头；也可以选择紫色光点标记真实点击位置。此可选模式在部分应用或远程桌面中可能有不同表现，保留系统箭头最稳妥。

应用采用本地 ad-hoc 签名，尚未取得 Apple 公证。若 macOS 拦截，确认文件来源后，先尝试打开，再到「系统设置 → 隐私与安全性」为此应用选择「仍要打开」。无需关闭系统安全功能，也不要求授予辅助功能或输入监控权限。

## 构建

准备 Xcode 命令行工具（`xcode-select --install`）后，在仓库根目录运行：

```sh
./Source/build.sh
```

生成 `Source/build/满区鼠标.app`。构建脚本编译 Apple Silicon 与 Intel 通用二进制，使用本地 ad-hoc 签名，不安装应用，不修改系统鼠标主题。

## 验证

```sh
app="Source/build/满区鼠标.app"
"$app/Contents/MacOS/ManquCursor" --self-test
"$app/Contents/MacOS/ManquCursor" --window-test
```

- `--self-test`：图集尺寸、73 个预期帧、16 个方向索引、追随、左右方向、点击、休眠唤醒、多屏边缘、点击动效关闭。
- `--window-test`：登录的 macOS GUI 中核验实际菜单栏、透明非激活窗口、鼠标穿透、窗口呈现与清理。使用合成内部输入，不注入真实用户鼠标或按键。
- 已在 Apple Silicon Mac mini / macOS 26.5.1 实测；Intel 仅编译与打包，尚未实机验收。人工桌面交互及可选紫点替代系统箭头模式未实机验收。

演示视频通过真实应用的运动状态机和 AppKit 视图渲染，使用合成鼠标轨迹，在独立模拟工作区展示；不是用户桌面录屏。复现需要 FFmpeg、Python 3 和 Xcode 命令行工具：

```sh
./tools/render-demo.sh
```

## 实现与隐私

- Swift / AppKit 原生非激活透明窗口，无外部运行时依赖。
- 读当前鼠标位置与按键状态，不监听键盘、不注入事件、不保存指针轨迹、不联网。
- 适配显示器边界、鼠标按下边沿和有限速度的追随。动效被关闭时不再触发点击动画。
- 无后台长期服务、无开机自启，暂停或退出时收起窗口。

素材来源见 [NOTICE.md](NOTICE.md)；本仓库现已公开供查看和下载。公开本仓库不等于授予素材或代码的再发行、商业使用或再许可权。
