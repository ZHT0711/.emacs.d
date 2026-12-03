# 上游功能补齐验证（2026-12-03）

本轮在本地补齐了 Cape 补全来源、带语法库检测和回退的 JS/TS/JSX/TSX 模式、TS/TSX JSDoc、NonGNU 清华源、环境入口和可失效的可执行文件缓存、启动钩子首页、CMake/Jai/Python 配置、emureader、magit-fast、Winner、列指示器和新版折叠缓存能力。

## 资源控制

- Cape、语言模式、阅读器和 Magit 扩展按需加载；新增语言服务器不会自动下载或启动。
- executable-find 只缓存成功的本地查找，校验 PATH/exec-path/后缀/相对目录及缓存目标，最多 256 项。环境重复初始化不会不断增长 PATH。
- 折叠缓存最多 128 个文件，磁盘读入上限 1 MiB，校验表类型、版本、范围和循环读入；关闭缓冲区释放数据，未变化不写盘，没有定时器或逐键保存。
- Winner 历史限制为 64 项，列指示器只在显示时生成 stipple，首页 SVG 仅在图形渲染需要时创建。
- 隔离 jai-mode 0.0.1 加载时对 JavaScript 全局语法常量的修改。

## 验证

- 15 项 ERT 行为回归全部通过：延迟加载、补全候选、环境幂等、缓存命中/失效/容量/相对目录/remote、模式选择与回退、JSDoc 实际高亮、首页不覆盖文件、窗口布局恢复、列指示器、折叠恢复和损坏数据、真实 Git 仓库的中文空格文件名与暂存刷新。
- GUI 运行同一组 15 项测试通过。最终又修正了折叠读取时 `read-circle` 的绑定顺序，并通过包含循环输入的批处理回归。
- 配置和测试共 16 个变更/新增 Lisp 文件通过 check-parens；Python 基准脚本通过语法检查，移入仓库后的完整 Windows GUI 冒烟验证成功。
- 修改行的空白检查通过。early-init.el 的仓库版本原本为 CRLF，因此检查使用 `git -c core.whitespace=trailing-space,space-before-tab,cr-at-eol diff --check`，没有为了检查重写整份文件换行符。
- 当前 LSP 不支持这些 .el 文件，未把空诊断当作通过；以上检查使用 Emacs 自身。

阅读器已在独立 GUI 进程中验证：原生模块加载、两页 PDF 渲染、公共命令队列的下一页/上一页均通过，图像解码尺寸为 1390×1390。两页图像 SHA-256 分别为 `702a60aaa264f1200cd0e9abc049364d07ee5786052d5a0a394d66265ce17e09` 和 `2b04ba2790b07ef0a1d7d2c3463c51c131e031ced57ca493eb3c99d8f2f4bc02`，确实渲染了不同页面。此前组合 ERT/延迟定时器的探针存在窗口及队列时序干扰，最终采用捕获阅读窗口的独立探针验证。

本机 Windows 阅读器构建使用 UCRT64 MuPDF 和 pthread，模块位于忽略的 `elpa/emureader-0.4.0/emureader-dyn.dll`，依赖安装增加约 205 MiB 磁盘占用；只有打开阅读器时才加载模块和线程。语法库 DLL 位于忽略的 `tree-sitter/`。这些本机二进制没有加入 Git，其他机器仍需自行安装/构建。

已知非致命提示：当前 Yasnippet 与 Emacs 32 的 TypeScript 虚拟父模式在首次激活时会出现 `Inconsistent hierarchy`，测试中的模式选择、补全候选及 JSDoc 字体化仍通过。这轮没有修改第三方 Yasnippet 的实现，不能宣称全部交互流程零警告。

## 配置整体启动对照

用本轮开始时 HEAD（`80874b7`）的归档与当时的功能补齐工作区，共用现有 elpa、字体和 Windows Emacs，交错各启动四个新 GUI 进程。各使用隔离的持久化目录，无包安装或升级。记录配置加载到启动钩子的耗时和 Windows 进程内存；1 秒空闲采样仅用于短期比较，不代表长期空闲占用。

推送前保留并整合了远端截至 `a7bba45` 的 Ubuntu、字体和状态栏更新。下表是整合前的采样记录，整合后另做行为回归，不把原基准标作整合后的性能复测。

| 中位数 | 修改前 | 修改后 |
| --- | ---: | ---: |
| GUI 配置加载 | 1.723 秒 | 1.513 秒 |
| 空闲工作集 | 110.73 MiB | 110.78 MiB |
| 空闲私有内存 | 97.19 MiB | 97.31 MiB |
| 1 秒空闲 CPU 时间 | 93.75 毫秒 | 101.56 毫秒 |

八个进程均有首页、没有启动警告；Cape/CMake/Jai/emureader/magit-fast/Python 等被检查的按需包未加载。测量使用暖文件缓存，没有控制操作系统后台负载；只能说明本机短期测量未发现新增功能带来明显启动内存增幅，不能承诺普遍提速或“没有优化空间”。MPS 下 `garbage-collect` 不是跨进程堆大小归一化的依据，此处使用实际 Windows 进程内存。

GC 专项另见 [Windows GC 实测](windows-gc-comparison-20261203.md)。最终保留现有 GC 设置，不把 Windows MPS 的结论推广到 Linux。

完整日志、基准原始结果、安装/构建记录、阅读器探针和可恢复的 `baseline.tar` 位于 `C:/Users/skowosy/AppData/Local/Temp/emacs-feature-upgrade-20261203/`。安装时生成在配置根目录的 quickstart 和 projects.eld 已移动至其中的 `generated-artifacts/`，实际使用的 `elpa/package-quickstart.el` 保留。
