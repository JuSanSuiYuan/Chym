# chymTerm

Wave Terminal + MobaXterm Style Terminal

## 设计哲学

继承 Zig 的"简洁与显式"核心理念：
- 命令直观，无魔法参数，输出可预测
- 每个命令的输入/输出明确，无隐式依赖
- 终端操作与 Chym 双环模型联动
- GPU 加速渲染，响应迅速
- 支持 ring0 内联汇编，直达硬件

## Features

- Tab-based terminal management
- SSH session management
- SFTP file transfer
- Built-in chymSh
- Multi-panel layout
- GPU-accelerated rendering
- 显式控制：无运行时庇护，必须直面操作后果

## 核心命令设计

```bash
# 基础开发
chym run main.chym          # 运行 Chym 程序（宿主模式）
chym build main.chym -o app # 编译为可执行文件

# 裸机部署（显式控制，类 Zig 思维）
chym build --target=native main.chym -o myos.img
chym run --target=native --qemu myos.img
chym build --target=native --iso main.chym -o myos.iso

# 混合编译（Chym 独有能力）
chym build --target=wasm32-wasi -o .wasm
chym build --target=hybrid -o .hybrid

# 内存诊断（类 Zig 的显式思维）
chym mem-analyze app         # 分析内存布局
chym check-unsafe main.chym  # 检查 ring0 代码的安全风险

# 与 ima 知识库联动（终端版 ESDN）
chym ask "ring0 中如何实现 SIMD 矩阵乘法？"
# → 调用 ima 检索，返回代码示例和文档链接
```

## CLI 与 GUI 的符号分工

| 符号前缀 | 语义       | 适用场景             | 示例                          |
|----------|------------|----------------------|-------------------------------|
| `.`      | 系统级指令 | chymSh 内部命令      | `.ring0`, `.load`, `.wasm`    |
| `@`      | 智能体寻址 | chymCode 内 AI 交互  | `@ai`, `@ima`, `@spec`        |
| 无前缀   | CLI 命令   | chymTerm 终端命令    | `chym run`, `chym build`     |

## Layout

```
┌─────────────────────────────────────────────────────────┐
│ 标签1 • 标签 2 • 标签 3 • [+]                              │
├─────────────────────────────────────────────────────────┤
│ 左面板: SSH 会话管理        │ 主终端 : chymSh              │
│ • 服务器列表               │                             │
│ • 会话分组                 │ $ chymSh                   │
│ • 快速连接                 │ chym> ring1                │
│                          │ chym> println!("Hello")    │
│ 右面板: 文件传输           │ Hello                      │
│ • SFTP 浏览器               │                             │
│ • 拖拽上传 / 下载            │                             │
│ • 同步目录                 │                             │
└─────────────────────────────────────────────────────────┘
```

## SSH Session Management

- Quick connect dialog
- Session grouping
- Key-based authentication
- Port forwarding

## File Transfer

- Drag and drop upload
- SFTP browser
- Directory synchronization
- Progress tracking

## Keyboard Shortcuts

- Ctrl+T  New tab
- Ctrl+W  Close tab
- Ctrl+Tab  Next tab
- Ctrl+Shift+Tab  Previous tab
- Ctrl+L  Clear terminal
- Ctrl+D  Send EOF
- Ctrl+C  Interrupt

## Development Status

- Core terminal: 规划中
- SSH module: 规划中
- SFTP module: 规划中
- Multi-panel: 规划中
- ima 知识库集成: 设计中

---
chymTerm Development Team