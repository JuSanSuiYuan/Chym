# Chym 异步 I/O 架构实现文档

## 概述

本文档描述 Chym 语言中融入 io_uring 的异步 I/O 架构实现。该架构实现了双环安全模型下的统一 I/O 抽象层，支持多种后端无缝切换。

## 架构层次

### 1. Ring1 统一抽象层 (`lib/io/io.chym`)

提供平台无关的统一 I/O 接口：
- `文件句柄` - 文件操作抽象
- `网络套接字` - 网络操作抽象
- `Io调度器` - I/O 后端调度器
- `执行后端` - 枚举所有支持的后端类型

### 2. 后端实现

#### 线程池后端 (`lib/io/线程后端.chym`)
- 传统多线程 I/O 模型
- 阻塞/非阻塞 I/O + 线程池调度
- 适用于通用逻辑、CI/CD 沙箱

#### io_uring 后端 (`lib/io/uring后端.chym`)
- Linux io_uring 事件驱动模型
- Ring0 优化层直接操作共享内存
- SOA (Structure of Arrays) 优化提交队列
- 适用于高并发网络服务器、边缘 AI

#### WASI 后端 (`lib/io/wasi后端.chym`)
- WASM 兼容的 I/O 接口
- 预打开目录管理
- WASI 向量 I/O 支持

### 3. 智能调度器 (`lib/io/调度器.chym`)

运行时智能后端选择：
```
Linux >= 5.1 + io_uring支持 -> io_uring
macOS + kqueue支持 -> GCD 事件驱动
WASM 环境 -> WASI 接口
默认回退 -> 线程池
```

## 编译选项

```bash
# 默认编译：使用 WASI I/O 后端
chym build main.chym -o app

# 原生高性能编译：启用 io_uring 加速
chym build --target=native --io-backend=io_uring main.chym -o app

# 混合编译：运行时自动选择最优 I/O 后端
chym build --target=hybrid --io-backend=auto main.chym -o app.hybrid
```

## 开发体验

### 零修改切换 I/O 模型

业务代码完全解耦，无需修改任何代码：

```chym
ring1 module 网络服务器
import chym::io

fn 处理请求(连接: Tcp连接, io: *Io调度器) !void
    let 请求 = io::读取(io句柄, 缓冲区).or_return?
    let 响应 = 处理逻辑(请求)
    io::写入(io句柄, 响应).or_panic!("写入失败")
```

### 入口代码（显式装配 I/O 模型）

**传统多线程模式：**
```chym
ring1 fn main() !void
    var io = Io调度器::初始化线程模式()
    return 启动服务器(&io)
```

**io_uring 事件驱动模式：**
```chym
ring1 fn main() !void
    var 事件io = Io调度器::初始化uring模式()
    return 启动服务器(&事件io)
```

## CLI 工具

### io-analyze 命令
分析程序的 I/O 调用路径与内存开销：
```bash
chym io-analyze app
```

### check-unsafe 命令
检查 Ring0 代码中 io_uring 共享内存的安全风险：
```bash
chym check-unsafe main.chym
```

## 安全考虑

### Ring0 代码审计
- 内联汇编必须经过严格审查
- 共享内存操作需添加内存屏障
- io_uring 队列需防止溢出

### 双环安全模型
- Ring1: 用户态安全模式，默认执行环境
- Ring0: 底层控制模式，需要显式声明 `ring0` 和 `run0`

## 文件结构

```
lib/io/
├── io.chym           # 统一 I/O 抽象层
├── 调度器.chym        # 智能后端选择器
├── 线程后端.chym      # 线程池 I/O 后端
├── uring后端.chym     # io_uring I/O 后端
└── wasi后端.chym      # WASI I/O 后端

lib/工具/
├── io分析.chym        # I/O 分析工具
└── 安全检查.chym      # 安全检查工具

examples/
├── 网络服务器示例.chym      # 线程池模式示例
└── 网络服务器uring示例.chym  # io_uring模式示例
```

## 性能对比

| 场景 | 线程池后端 | io_uring 后端 | WASI 后端 |
|------|-----------|--------------|----------|
| 低并发 (<100) | 良好 | 良好 | 良好 |
| 中并发 (100-10K) | 一般 | 优秀 | 一般 |
| 高并发 (>10K) | 差 | 优秀 | 不适用 |
| 启动时间 | 快 | 中等 | 最快 |
| 内存开销 | 中等 | 低 | 最低 |

## 扩展性

该架构设计允许轻松添加新的 I/O 后端：
1. 实现 `io后端基类` trait
2. 在 `执行后端` 枚举中添加新类型
3. 在 `Io调度器` 中添加后端切换逻辑
4. 更新 `调度器::选择最佳io后端` 函数
