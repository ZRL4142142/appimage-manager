# AppImage 管家

基于 Flutter 与 Material 3 的 Linux AppImage 管理器：发现并解析 AppImage、启动应用、集成到系统应用菜单，并通过管理器自实现的更新器校验摘要、原子替换旧版本。

> 界面语言为中文，默认窗口 1320×860，支持窄窗口底部导航与宽窗口侧栏，提供浅色 / 深色 / 跟随系统主题与 8 套 Material 3 种子色。

![应用库](screenshots/library.png)

## 功能

- **应用发现与解析**
  - 扫描默认应用库 `~/Applications` 以及用户添加的额外目录（最多 4 层，跳过隐藏目录、符号链接与常见缓存目录）。
  - 只读解析 ELF 头、类型 2 AppImage 的 SquashFS 元数据（`.desktop`、图标、内置 `.upd_info`），**从不通过扫描执行 AppImage**。
  - 缓存语言无关的名称 / 评论映射，按系统区域选择显示语言；支持从文件名提取备用名称与版本号。
  - 支持读取尺寸、架构、AppImage 类型、版本、分类、内置更新信息，并提取 PNG / JPG / SVG 图标（SVG 经过安全过滤）。
- **应用管理**
  - 导入外部 AppImage：复制到应用库并设置 `755` 权限，显示复制进度，自动去重为 `-2` 等后缀，原文件保持不变。
  - 修复执行权限（`chmod +x`，无需管理员权限），启动应用，收藏，搜索，按名称 / 修改时间 / 大小 / 最近启动排序，在网格与列表视图之间切换。
  - 从列表隐藏（只写入 `ignored_paths`，不删除文件，可在设置中恢复）；移至回收站使用 `gio trash`，失败时不会回退为永久删除。
- **用户级桌面集成**
  - 在 `~/.local/share/applications/appimage-manager-<id>.desktop` 写入属于管理器的桌面文件，并把图标复制到 `~/.local/share/appimage-manager/icons/`。
  - **不使用 AppImage 内嵌的 `Exec`**；`Exec` 永远只引用 AppImage 自身路径，并转义引号、反斜杠、百分号等字段。
  - 可选调用 `update-desktop-database` 刷新菜单；失败不影响桌面文件本身。
- **自行实现的更新器**
  - 每个应用可配置 JSON 更新清单 URL（优先），或使用 AppImage 内置更新信息：
    - `zsync|<url>` → 读取 zsync 控制文件，校验 SHA-1 与 Length；
    - `gh-releases-zsync|owner|repo|tag|pattern` → 通过 GitHub Releases API 查找资源、读取 zsync 控制文件并校验 SHA-1 与 Length。
  - JSON 清单地址与下载地址必须为 HTTPS，并强制要求合法的 64 位 SHA-256 摘要。
  - 下载到**同目录临时文件**，校验大小与摘要、`chmod 755` 后再通过重命名原子替换原文件；校验失败或下载中断时保留原文件并清理临时文件。
  - 启动时自动检查更新（6 小时内不重复检查已检查项）；可在设置中开启“发现更新后自动安装”（默认关闭）。
  - 更新后重新扫描元数据，若原应用已集成到应用菜单则自动重写桌面文件。
- **现代化界面**
  - Material 3（`material_ui`）动态色彩，宽侧栏 / 窄底部导航，SnackBar 提示，应用详情对话框，错误与空状态引导。
  - 支持将 AppImage 文件或文件夹拖放到窗口（文件夹添加为扫描目录，文件进入导入流程），也可通过文件选择器添加。
  - 设置页集中管理外观、应用库目录、扫描目录、自动集成、更新器开关、隐藏项恢复、安全边界说明与关于信息。

更多截图：

| 应用详情 | 可用更新 |
| --- | --- |
| ![应用详情](screenshots/detail.png) | ![可用更新](screenshots/updates.png) |

| 设置（深色） | 应用库（深色） |
| --- | --- |
| ![设置深色](screenshots/settings-dark.png) | ![应用库深色](screenshots/library-dark.png) |

## 安全边界

AppImage 格式本身不提供 Flatpak 那样的沙箱，管理器自身只能约束**自己的行为**，不能限制被启动的 AppImage 获得的权限（它以当前用户身份运行，拥有当前用户的文件和网络访问权限）。请只运行来源可信的 AppImage。

管理器遵循以下边界：

1. **以当前用户运行，不提权**：不调用 `sudo` / `pkexec`，不写系统目录；所有写入限定在用户目录：
   - 配置：`~/.config/appimage-manager/config.json`
   - 缓存：`~/.cache/appimage-manager/{metadata,icons}`
   - 数据：`~/.local/share/appimage-manager/icons`
   - 桌面文件：`~/.local/share/applications/appimage-manager-*.desktop`
   - 应用库：默认 `~/Applications`
2. **扫描与解析不执行 AppImage**：
   - 只读读取 ELF 头与节表，获取架构、AppImage 类型与 `.upd_info`。
   - 通过受信任的 `unsquashfs` 以 `-o <offset>`、`-ll` / `-cat` 只读读取 SquashFS 中的根级 `.desktop` 与白名单图标文件；限制输出大小（目录列表 8 MiB、desktop 256 KiB、图标 4 MiB）和执行时间（10–15 秒），超时或超限即终止。
   - 扫描不跟随符号链接，跳过系统目录与常见依赖目录；不执行 AppImage 内的 `Exec` 或任何脚本。
   - 读取图标时校验文件魔数；SVG 图标拒绝 `<!ENTITY`、`<!DOCTYPE`、`<script`、`<foreignObject`、`javascript:`、`<image` 与外部 HTTP 引用。
3. **导入与删除**：
   - 导入仅复制文件到应用库，不移动或删除原文件。
   - 从列表隐藏只记录路径，不删除文件，可在设置里一键恢复。
   - 删除只通过 `gio trash -- <path>` 移入回收站；`gio` 缺失或操作失败时返回错误，不会回退成永久删除。
4. **执行与桌面集成**：
   - 只有用户明确点击“启动”或“修复权限并启动”才会执行 AppImage；外部命令通过参数数组启动，不经过 shell。
   - 生成的 `.desktop` 文件中的 `Exec` 只指向 AppImage 自身路径，不采用 AppImage 内嵌的 `Exec`；桌面文件与图标都存放在用户目录。
   - 启动时以 AppImage 所在目录作为工作目录；缺少 `/dev/fuse` 时设置 `APPIMAGE_EXTRACT_AND_RUN=1` 回退运行。
5. **更新通道**：
   - 只允许 HTTPS 更新源；仅在显式调试环境变量 `APPIMAGE_MANAGER_ALLOW_INSECURE_UPDATES=1` 下允许回环地址 HTTP。
   - 拒绝 URL 中内嵌凭据；手动关闭自动重定向，对每一跳重新校验协议与主机，最多 5 跳；限制响应体与下载大小，设置连接 / 空闲 / 读取超时。
   - JSON 清单必须提供合法 SHA-256；内置 zsync 使用控制文件中的 SHA-1 与 Length；摘要或大小不一致时拒绝替换。
   - 下载文件必须先写入同目录临时文件，校验通过并设置执行权限后再原子替换；任何失败都不会改动原文件。
6. **AppImage 沙箱限制提醒**：管理器不会给被启动的 AppImage 添加命名空间、seccomp 或沙箱隔离；如需沙箱请使用 Flatpak、Firejail 等外部机制。管理器自身只做保护用户数据与避免误执行的边界控制。

## 更新源格式

### JSON 更新清单（推荐）

在应用详情中点击“更新源设置”，填写 HTTPS JSON 清单 URL：

```json
{
  "version": "1.3.0",
  "notes": "更新说明（可选）",
  "published_at": "2026-12-20",
  "assets": {
    "aarch64": {
      "url": "https://example.com/App-1.3.0-aarch64.AppImage",
      "sha256": "<64 位十六进制 SHA-256，必填>",
      "size": 12345678
    }
  }
}
```

- `assets` 的键需匹配当前应用架构，支持 `aarch64/arm64`、`x86_64/amd64/x64`、`armhf/armv7l`、`i386/i686/x86`、`riscv64` 别名。
- `sha256` 必填；`size` 可选但建议提供（用于额外的大小校验）。`url` 必须为 HTTPS。
- 远程版本低于当前版本时视为已是最新；远程版本与当前版本相同但摘要不同（重新发布）时会提示可更新。

### 内置更新信息

AppImage 的 `.desktop` 字段或 ELF `.upd_info` 节中可包含：

- `zsync|<zsync 控制文件 URL>`
- `gh-releases-zsync|<owner>|<repo>|<tag>|<asset 匹配模式>`（`tag` 可填 `latest`）

zsync 模式当前用于**整包下载并校验 SHA-1 与 Length**，不实现块级差分下载；GitHub 模式通过 GitHub Releases API 查找匹配资源及对应的 zsync 控制文件。

## 安装与运行

从 [Releases](https://github.com/ZRL4142142/appimage-manager/releases) 下载 `AppImage-Manager-<版本>-<架构>.AppImage`：

```bash
chmod +x AppImage-Manager-1.0.0-aarch64.AppImage
./AppImage-Manager-1.0.0-aarch64.AppImage
```

- 默认包为 **aarch64** 构建；归档内包含 Flutter 引擎、`libapp.so` 与只读解析工具 `unsquashfs`。
- 打包后的 AppImage 仍需要系统提供 GTK 3、GL/EGL（Mesa 等）与基础图形库；`gio`、`xdg-open`、`update-desktop-database` 为可选系统工具。
- **无 FUSE 环境**（容器、部分系统）：
  ```bash
  APPIMAGE_EXTRACT_AND_RUN=1 ./AppImage-Manager-1.0.0-aarch64.AppImage
  ```
  在 `/proc/self/exe` 行为异常的受限沙箱中，可同时指定：
  ```bash
  TARGET_APPIMAGE="$PWD/AppImage-Manager-1.0.0-aarch64.AppImage" APPIMAGE_EXTRACT_AND_RUN=1 ./AppImage-Manager-1.0.0-aarch64.AppImage
  ```
- 不使用 FUSE 直接挂载时，AppImage 运行时的解包行为由 AppImage runtime 自身决定；管理器启动子 AppImage 时在缺少 `/dev/fuse` 的情况下会自动设置 `APPIMAGE_EXTRACT_AND_RUN=1`。

## 从源码构建

环境要求：

- Flutter 3.50.x（本仓库使用 `material_ui` 包；开发时验证版本为 Flutter 3.50.3 / Dart 3.14.3，Linux arm64）。
- Linux 桌面构建依赖：`clang`、`cmake`、`ninja-build`、`pkg-config`、`libgtk-3-dev`。
- 打包工具：`squashfs-tools`（`mksquashfs` / `unsquashfs`）、`desktop-file-utils`、`appimagetool`。

```bash
flutter pub get
flutter analyze
flutter test
```

构建并生成 AppImage：

```bash
APPIMAGETOOL=/path/to/appimagetool scripts/build_appimage.sh
# 输出：dist/AppImage-Manager-1.0.0-aarch64.AppImage（x86_64 主机上为 x86_64）
```

脚本会：

1. 运行 `flutter build linux --release --no-tree-shake-icons`（Flutter 3.50 在缺少 `font-subset` 工具时无法裁剪图标字体，因此显式关闭裁剪）。
2. 组装 `build/appimage/AppImage-Manager.AppDir`：Flutter 产物放入 `usr/bin/`（`lib/` 与 `data/` 与可执行文件同目录，匹配 `$ORIGIN/lib` RUNPATH），写入 `AppRun`、桌面文件、图标与 `unsquashfs`。
3. 调用 `appimagetool` 生成 type 2 AppImage 到 `dist/`。

开发调试可直接运行产物：

```bash
flutter run -d linux
# 或
./build/linux/arm64/release/bundle/appimage_manager
```

## 测试

```bash
flutter analyze
flutter test
```

当前测试覆盖：

- `test/desktop_entry_codec_test.dart`：`.desktop` 解析、本地化回退、分类清洗、生成桌面文件时 `Exec` 仅引用 AppImage 路径及字段转义。
- `test/appimage_inspector_test.dart`：构造带 ELF `AI\x02` 魔数 + SquashFS 的合成 AppImage，验证元数据、图标提取、SVG 安全过滤与缺失 SquashFS 时的告警。
- `test/update_service_test.dart`：JSON 清单检查、SHA-256 / 大小校验、错误摘要拒绝且保留原文件、缺失摘要拒绝、HTTP 源拒绝、版本比较、zsync 控制文件与 SHA-1 更新安装。
- `test/app_state_test.dart`：扫描、修复权限、收藏持久化、桌面集成与移除、导入复制 / 自动集成 / 重名去重、隐藏与恢复、更新检查、更新安装保持集成、失败更新回滚。
- `test/widget_test.dart`：`HomeShell` 空状态渲染冒烟测试。

## 项目结构

```text
lib/
  main.dart / app.dart / theme.dart
  models/            配置、条目、更新快照模型
  state/app_state.dart
  services/          环境、配置存储、扫描、解析、桌面集成、启动、回收站、更新传输 / 更新器、原生桥接
  utils/             ELF 读取、desktop 编解码、zsync 解析、版本 / 格式化 / ID 工具
  ui/                主壳、页面、对话框、卡片、列表项、图标与控件
assets/              Logo 与多尺寸应用图标（打包使用）
packaging/           AppRun、桌面文件、squashfs-tools 许可证说明
scripts/             AppImage 打包脚本
linux/               Flutter Linux runner（标题、尺寸、拖放桥接、窗口图标）
test/                单元 / 集成 / 组件测试
screenshots/         README 截图
```

## 已知限制

- 启动 AppImage 后其行为完全由该 AppImage 决定；管理器不提供沙箱隔离。
- 类型 1 AppImage（ISO9660）仅解析文件名与基础信息；完整元数据提取针对类型 2（SquashFS）。
- zsync 更新当前为整包下载 + SHA-1 / 大小校验，不做块级差分。
- SVG 图标过滤采用保守黑名单，而不是完整 XML 净化器。
- 受限环境（容器 / 无 FUSE / 非常规 `/proc/self/exe`）可能需要按上文设置运行时环境变量。
- AppImage 中随包分发 `unsquashfs` 仅作为独立只读解析工具，其许可证为 GPL-2.0-or-later；许可证与版权说明随包放在 `usr/share/doc/squashfs-tools/copyright`（仓库副本见 `packaging/squashfs-tools.copyright`）。本仓库自身代码采用 MIT 许可证。

## 许可证

本项目代码采用 [MIT License](LICENSE)。随包分发的第三方组件保留各自许可证（Flutter 及其依赖遵循各自开源许可证，`unsquashfs` 遵循 GPL-2.0-or-later）。
