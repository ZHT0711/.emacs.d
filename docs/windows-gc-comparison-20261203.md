# Windows GC 对照实测（2026-12-03）

结论：保留现有 GC 配置，不加入上游的空闲 `garbage-collect` 回调。没有修改 GC 运行代码，Linux 的 GC 设置和启动恢复钩子均保持原样。

## 当前构建的关键差异

本机为 Windows Emacs 32.0.50（构建 5cc99aa3），`system-configuration-features` 包含 `MPS`。内置变量文档明确说明：使用 MPS 时，`gc-cons-threshold` 和 `gc-cons-percentage` **均不生效**。

因此，不能把这次结果解释为“32 MiB 比无限阈值更好”，也不能把 `gcs-done` / `gc-elapsed` 当作 MPS 自动收集的完整计数和耗时。测量另外采集了 Windows 进程的 PrivateUsage、WorkingSetSize、CPU 时间，以及 `igc-info` 的 committed / spare-committed。

比较的两套策略：

- 现有：启动时 128 MiB / 0.6，启动钩子恢复 32 MiB / 0.1，没有额外空闲 GC 回调。
- 上游：交互模式下两个变量均为 `most-positive-fixnum`，另加 `(run-with-idle-timer 5 t #'garbage-collect)`。

重复空闲定时器的真实语义是每个空闲周期达到 5 秒时执行一次，并非一直空闲时每 5 秒执行一次。

## 方法与结果

使用相同完整配置、相同 Emacs、相同包目录、相同字体和生成的测试文件，仅替换 GC 策略。采样配置为 `80874b7` 加本轮功能补齐工作区；推送前另整合了远端截至 `a7bba45` 的 Ubuntu、字体和状态栏更新，本文保留原始采样，不将其标作整合后的性能复测。每套策略启动三个新 GUI 进程，顺序为：现有、上游、上游、现有、现有、上游。

每个进程打开各含 500 个函数的 Lisp、TypeScript、Python 文件，执行 60 次编辑 / 字体化 / 重绘操作，重放 720 次 Orderless 补全匹配及 1000 项 JSON 响应解析，再观测 12 秒空闲尾段。文件均位于临时目录，不编辑实际项目文件。

以下为每套三个进程结果的中位数；P95 先在每个进程内计算，再取中位数。

| 指标 | 现有方案 | 上游方案 |
| --- | ---: | ---: |
| GUI 配置加载 | 1.541 秒 | 1.665 秒 |
| 编辑 / 字体化 / 重绘回放 P95 | 52.2 毫秒 | 58.7 毫秒 |
| 补全 + JSON 解析回放 P95 | 24.9 毫秒 | 38.2 毫秒 |
| 720 次补全 + JSON 解析总耗时 | 9.02 秒 | 12.48 秒 |
| 空闲尾段私有内存 | 244.7 MiB | 243.0 MiB |
| 空闲尾段工作集 | 245.1 MiB | 243.4 MiB |
| MPS committed | 205.9 MiB | 204.1 MiB |
| 最后 6 秒空闲 CPU 时间 | 171.9 毫秒 | 171.9 毫秒 |

上游的回调在三个进程中都实际执行了，回调用时分别约 0.066、0.050、0.045 毫秒。各进程的 MPS committed 在工作完成和空闲尾段之间没有下降。两套私有内存只相差约 0.7%，没有足够收益支持切换；回放耗时也没有显示上游更快。

限制：

- 这是脚本操作与响应解析回放，不是真人键盘输入延迟、真实 LSP 联网耗时或单独的 GC 停顿。
- 键盘宏不会重置 `current-idle-time`，上游空闲回调可在回放期间跨过 5 秒时执行。原始检查点保留了 idle_seconds，不能据此推断真实连续打字期间的空闲行为。
- 只有每套三个进程，存在系统负载、MPS 内部调度和计时噪声，不把所有耗时差异归因于 GC。未纳入试跑、超时未完成进程和脚本移入仓库后的冒烟验证。
- 没有测 Linux 或使用传统 GC 的 Windows Emacs，不外推这些结论。

## 证据与复现

汇总与六个进程的记录见 [windows-gc-comparison-20261203.json](windows-gc-comparison-20261203.json)。其中还记录了 GC 配置块与本轮开始时 HEAD 完全一致的校验和。完整逐次操作数据、20 毫秒进程采样、日志位于该 JSON 的 `raw_directory`。

复现工具是 [run.py](../tests/windows-gc/run.py) 和 [probe.el](../tests/windows-gc/probe.el)。只支持 Windows MPS 构建，在 Linux 上会直接拒绝运行；默认把结果写入系统临时目录。请在系统负载稳定时运行：

```powershell
python tests/windows-gc/run.py a:personal b:upstream c:upstream d:personal e:personal f:upstream
```

可用环境变量 `NN_EMACS_EXE` 指定 Emacs 路径、`NN_CONFIG_ROOT` 指定配置目录、`NN_GC_OUTPUT_DIR` 指定结果目录。脚本不会安装或升级包，不会修改 GC 配置文件，也不向其他窗口发送键盘输入。
