# Elegant Emacs

**默认 Emacs，按需 Vim。**

日常保留熟悉的 Emacs 键位；想快速移动、选择、修改时，按 `C-z` 进入 NORMAL，再按一次回到 EMACS。

![默认 EMACS 状态：紫色徽标与 Catppuccin Mocha](example/emacs.png)

<details>
<summary>查看 NORMAL 状态</summary>

![NORMAL 状态：绿色 Vim 图标与原生 Evil 操作](example/normal.png)

</details>

*Windows 图形界面 · Catppuccin Mocha · TSX（web-mode）*

## 编辑方案

| 状态 | 使用方式 |
| --- | --- |
| **EMACS** | 普通编辑缓冲区默认进入，沿用 Emacs 与个人快捷键 |
| **NORMAL** | `C-z` 切入，使用 Vim 移动、操作符和 `SPC` 菜单；`C-z` 返回 EMACS |
| **INSERT** | 从 NORMAL 按 `i` 进入，`Esc` 返回；保留完整 Evil 原生绑定 |

Help、Shell 等特殊主模式保留 Evil 原有的初始状态约定。

## 几个特点

- **状态一眼可见**：Catppuccin Mocha，紫色 Emacs 徽标、固定绿色 Vim 图标；语言模式旁显示对应的 Nerd Font 图标，Git 与诊断信息按需显示。
- **补全不抢回车**：Corfu 用 Tab 确认，RET 留给换行；Vertico、Orderless、Consult 负责查找与筛选。
- **脚本统一编辑**：JS / TS / JSX / TSX 使用 web-mode，状态栏按具体语言显示名称和图标；不依赖这些语言的 tree-sitter 语法库，也不自动启动语言服务器。
- **保留 Emacs 开发工具**：Project、Eglot、Flymake、Magit、Dape；Speedbar 可以聚焦，日常切窗跳过侧栏。

## 常用入口

`SPC` 菜单在 NORMAL / VISUAL / MOTION 状态使用，EMACS / INSERT 的空格仍是普通输入。

| 按键 | 操作 |
| --- | --- |
| `SPC SPC` / `SPC b b` / `SPC b k` | Consult 切换缓冲区 / 关闭当前缓冲区 |
| `SPC f f` / `SPC f r` / `SPC f s` | 打开文件 / 最近文件 / 保存文件 |
| `SPC g g` / `SPC g l` | Magit 状态 / 当前文件 Git 日志 |
| `SPC s f` / `SPC s g` / `SPC s l` | 项目文件 / Ripgrep 搜索 / 当前缓冲区行搜索 |
| `SPC c a` / `SPC c d` / `SPC c r` / `SPC c x` | 代码操作 / 定义 / 引用 / Flymake 诊断 |
| `SPC h d` / `M-x nn-doctor` | 环境与依赖诊断报告 |
| `SPC v` / `SPC p` | 选择 / 粘贴、寄存器与粘贴历史 |
| `SPC u` / `SPC j` | 撤销重做 / 跳转历史 |
| `SPC w` | 切窗、分屏与窗口管理 |
| `M-o` | 聚焦 Speedbar |
| `C-x C-z` | GUI 最小化；TUI 挂起到 Shell，用 `fg` 恢复 |

Linux TUI 里，`C-z` 由 Emacs 接收并用于切换编辑状态；外部 Shell 原有的作业控制不变。

## 开始使用

需要 **GNU Emacs 31+**、Git 与 GnuPG（`gpg`，用于校验 GNU/NonGNU ELPA 包签名；如未加入 `PATH` 可设置 `epg-gpg-program`，旧密钥环可安装 `gnu-elpa-keyring-update`）；首次安装需要联网。图形界面的默认英文字体为 [Ioskeley Mono](https://github.com/ahatem/IoskeleyMono)，字号 14pt；安装其标准版发布包 `IoskeleyMono.zip` 中的 TTF 文件即可。中文优先使用 LXGW WenKai Mono，图标使用 Symbols Nerd Font Mono；TUI 的字体与图标由终端负责。

先备份已有配置，再克隆到 Emacs 的用户配置目录：

```sh
git clone https://github.com/ZHT0711/.emacs.d.git ~/.emacs.d
```

克隆后正常启动 Emacs。首次启动或排查字体、图标与外部工具缺失时，可运行 `M-x nn-doctor`（或 `SPC h d`）查看诊断报告与安装提示。更新配置时请保留自己的 `custom.el`；语言服务器、格式化器、ripgrep 等外部工具按使用场景安装。

- `user-lisp/`：功能模块；`user-lisp/lang/`：语言配置。
- `user-lisp/init-local.el`：个人偏好；`custom.el`：Customize 保存的设置。
- `.nn/`：运行状态与缓存；与本地备份、已安装包一起留在本机。

基于 [zHaOdANiuu/.emacs.d](https://github.com/zHaOdANiuu/.emacs.d) 调整，保留模块化结构，按个人编辑习惯维护。
