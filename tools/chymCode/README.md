# chymCode

Zed + org-mode + trae solo AI 风格的内置 IDE。

## 核心特性

- org-mode 式结构：文档与代码混合，支持标题层级折叠
- 块内执行：代码块可直接在 IDE 内执行并显示结果
- GPU 加速编辑器：基于 Zed 架构，响应迅速
- 实时协作：多人同时编辑同一文件
- trae solo 式AI助手：从 PRD 到部署的全流程 AI 辅助
- 集成终端：内置 chymSh
- 语义分析：实时类型检查、错误提示
- ima 知识库集成：RAG + MCP 协议，消除 AI 幻觉

## AI 增强流程（接入 ima 知识库）

chymCode 通过三层架构确保生成代码符合 Chym 规范：

1. **第一层：ima 知识库检索（RAG 软上下文）**
   - 自动召回相关语法规范、最佳实践、异步标准模式
   - 精准寻址项目历史决策

2. **第二层：SPEC 硬规则校验（本地约束）**
   - 强制规则：必须使用 let 声明不可变变量
   - ring1 代码使用无大括号缩进风格
   - 禁止添加注释，通过中文命名实现自解释

3. **第三层：Trae Agent 执行（代码生成）**
   - 基于前两层上下文生成符合规范的代码

## AI 命令示例

```
@ai 创建一个简单的HTTP服务器，监听8080端口
@ai 根据PRD文档实现用户登录系统
@ai 解释这段代码的作用，并提供优化建议
@ai 为当前函数生成单元测试
@ai 将当前项目部署到 Vercel
@ima 查找 SOA 优化方案（精准寻址知识库）
@ima 如何在 ring0 中实现 SIMD 矩阵乘法？
```

## 快捷键

- Ctrl+.  打开 AI 助手面板
- Ctrl+Shift+.  直接输入 @ai 命令
- Ctrl+P  快速打开文件
- Ctrl+Shift+P  命令面板
- Ctrl+B  切换侧边栏
- Ctrl+`  打开集成终端

## 项目结构

```
chymCode/
├── editor/           编辑器核心
├── ai/               AI 助手（@ai/@ima 寻址范式）
│   ├── rag/          RAG 检索引擎
│   ├── spec/         SPEC 规则校验器
│   └── agent/        Trae Agent 执行器
├── syntax/           语法高亮
└── README.md
```

## 开发状态

- 核心编辑器: 规划中
- AI 助手: 规划中
- 语法高亮: 规划中
- ima 知识库集成: 设计中

---
chymCode 开发团队