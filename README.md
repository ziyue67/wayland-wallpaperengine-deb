# wayland-wallpaperengine-deb

把 [BhuwanJoshi-01/wayland-wallpaperengine](https://github.com/BhuwanJoshi-01/wayland-wallpaperengine)（`wwe` 命令行 + 补丁版 `linux-wallpaperengine` + GNOME Shell 扩展 + systemd 用户服务）打成 Debian / Ubuntu 的 `.deb` 包。

- 上游：<https://github.com/BhuwanJoshi-01/wayland-wallpaperengine>
- 引擎：<https://github.com/Almamu/linux-wallpaperengine>（提交 `b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d`，应用 wwe 的两个补丁：Wayland app-id、外部控制 socket）
- 打包版本：`wwe 0.4.0`，架构 `amd64`，测试环境 Ubuntu 26.04 (resolute) / Wayland / GNOME Shell 50

## 安装

从 [Releases](../../releases) 下载 `.deb`，然后：

```bash
sudo apt install ./wayland-wallpaperengine_*.deb
```

安装完成后：

1. **注销并重新登录一次**（GNOME Wayland 下新装的 Shell 扩展需要重新登录才会加载）。
2. 登录后顶栏会出现壁纸图标；或命令行：

```bash
wwe doctor                  # 检查环境
wwe list                    # 列出已订阅的工坊壁纸
wwe set 3652531378          # 按工坊 ID 设置
wwe set ~/Videos/rain.mp4   # 或任意视频文件
```

> 如果桌面会话的 `XDG_CURRENT_DESKTOP` 不含 `GNOME`（例如 Ubuntu 26.04 的 `Unity` 会话，底层仍是 GNOME Shell），
> `wwe` 会自动误判为 `layer-shell` 后端，需要执行一次：
> `wwe config backend=gnome`

也可以运行 `./install.sh` 自动下载最新 Release 的 deb 并安装。

## 包含的文件

| 路径 | 说明 |
| --- | --- |
| `/opt/linux-wallpaperengine/` | 补丁版引擎 + 精简版 CEF 运行时 + locales 等（约 330 MB） |
| `/usr/bin/linux-wallpaperengine` | 指向 `/opt/linux-wallpaperengine/linux-wallpaperengine` 的软链 |
| `/usr/bin/wwe` | 控制命令行（Python 3） |
| `/usr/share/gnome-shell/extensions/wayland-wallpaperengine@bhuwanjoshi-01.github.io/` | GNOME Shell 扩展（GNOME 46–51） |
| `/usr/lib/systemd/user/wwe.service` | 渲染器用户服务（随 `graphical-session.target` 启动） |
| `/usr/share/doc/wayland-wallpaperengine/` | copyright（GPL-3.0-or-later）、LICENSE、changelog |

## 使用前提

- **Steam 版 Wallpaper Engine 及其工坊壁纸**仍需要你自己拥有：`wwe list` 会扫描
  `~/.local/share/Steam/steamapps/workshop/content/431960` 与
  `~/.local/share/Steam/steamapps/common/wallpaper_engine/assets`。
- 普通视频文件（`wwe set xxx.mp4`）不依赖 Steam，只需要 `mpv`（已作为依赖）。
- 依赖的媒体库（`libmpv2`、`libavcodec62`、`libgl1`、`libglew2.2`、`libsdl2-classic` 等）由
  `apt` 自动安装；上面的依赖列表是按 Ubuntu 26.04 的包名写的，其它发行版/版本可能需要调整。

## 已知限制

- 部分 Wallpaper Engine 场景特效与视频解码还不完美（上游行为）。
- 本包**不包含** Steam、Wallpaper Engine 本体或任何工坊壁纸内容，只分发 GPL-3.0 的程序部分。
- 方案二（浏览器里 WebGL 渲染的 `dsh-plugin-wallpaper-engine` 插件）不在本包范围内。

## 自行构建 deb

前提：已用上游 `install.sh` 在本机构建过引擎（引擎在 `~/.local/opt/linux-wallpaperengine`，
源码在 `~/.local/share/wayland-wallpaperengine/src`）。然后：

```bash
packaging/build-deb.sh            # 产物输出到 dist/
# 可选环境变量：
#   ENGINE_DIR=... WWE_SRC=... WWE_VERSION=... ENGINE_REF=... packaging/build-deb.sh /path/out
```

打包脚本只依赖 `dpkg-deb`（`dpkg` 自带）。它会：

1. 复制引擎到 `/opt/linux-wallpaperengine`，建 `/usr/bin/linux-wallpaperengine` 软链；
2. 安装 `wwe` 到 `/usr/bin/wwe`，扩展复制到 `/usr/share/gnome-shell/extensions/`；
3. 用适配系统安装的 `wwe.service`（`ExecStart=/usr/bin/wwe run`）放到 `/usr/lib/systemd/user/`；
4. 生成 `control`、`postinst`、`md5sums`，用 `dpkg-deb --root-owner-group -Zxz` 打包并输出 `.sha256`。

## 许可

GPL-3.0-or-later。上游 `wwe` 与 `linux-wallpaperengine` 的版权归各自作者所有，详见 `LICENSE` 与包内 `copyright`。
