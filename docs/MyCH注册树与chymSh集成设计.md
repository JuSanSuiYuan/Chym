# MyCH 注册树系统设计说明书

## 目录

- [一、核心设计理念](#一核心设计理念)
- [二、双环权限模型](#二双环权限模型)
- [三、核心存储设计](#三核心存储设计)
- [四、Schema 类型系统](#四schema-类型系统)
- [五、注册变更监听](#五注册变更监听)
- [六、声明式配置 + 世代管理](#六声明式配置--世代管理)
- [七、事务原子性](#七事务原子性)
- [八、敏感数据加密存储](#八敏感数据加密存储)
- [九、纯文本存储格式](#九纯文本存储格式)
- [十、API 设计总览](#十api-设计总览)
- [十一、文件系统布局](#十一文件系统布局)
- [十二、总结：MyCH 注册树的融合创新](#十二总结mych-注册树的融合创新)

***

## 一、核心设计理念

### 1.1 借鉴来源

| 来源                        | 借鉴特性        |
| ------------------------- | ----------- |
| Windows 注册表               | 统一命名空间、层次结构 |
| Linux /proc               | 文本接口、进程视图   |
| macOSdefaults             | 人类可读格式      |
| iOS/Android 应用沙箱          | 权限隔离        |
| NixOS 系统配置                | 声明式配置、世代管理  |
| Carchive 归档               | 原子更新、版本回滚   |
| Android SharedPreferences | 键值存储、跨进程    |

### 1.2 统一命名空间

设计实现：

```
chym
1 ring1 module mych::registry
2
统一命名空间（借鉴 Windows 注册表）
3 //
路径表示注册项
4 // 类似 Windows HKLM\Software\...
命名空间
5 enum
系统级 ring0
6 | ring0
应用级 ring1
7 | ring1
用户级 ring2
8 | ring2
```

### 1.3 人类可读文本接口

设计实现：

```
chym
1 ring1 module mych::registry
2
人类可读文本接口（借鉴 Linux /proc）
3 //
读取系统信息
4 let info = registry::read("/system/cpu/info")
5 println!("{}", info)
6
输出示例：
7 cpu:
8   model = "MyCH-X1"
9   cores = 8
10   frequency = 3.2GHz
```

***

## 二、双环权限模型

### 2.1 设计来源

- iOS：应用沙箱隔离
- Android：运行时权限检查

### 2.2 ring 权限级别

```
chym
1 ring1 module mych::security
2
双环权限模型
3 //
应用沙箱隔离（借鉴 iOS/Android）
4 struct AppSandbox
5 app_id: str
6 permissions: PermissionSet
7 allowed_paths: []
8
9
权限类型
10 enum Permission
11 read
12 write
13 execute
14 admin
```

### 2.3 权限检查

```
chym
1 ring1 fn check_permission(ring: Ring, path: str, perm: Permission) -> bool
2 //
检查路径权限
3 let has_access = match ring
4 ring0 => true  // 系统级完全信任
5 ring1 => sandbox:: (app_id, path, perm)  // 应用级沙箱检查
6 ring2 => user:: (user_id, path, perm)  // 用户级限制更多
```

### 2.4 与各平台对比

| 维度    | iOS | Android | MyCH 注册树  |
| ----- | --- | ------- | --------- |
| 沙箱隔离  | ✅   | ✅       | ✅ 双环强制    |
| 运行时检查 | ✅   | ✅       | ✅ 编译时+运行时 |
| 权限粒度  | 粗   | 中       | 细         |
| 用户可控  | ❌   | 部分      | ✅         |

***

## 三、核心存储设计

### 3.1 存储结构

```
chym
1 ring1 module mych::registry
2
核心注册表存储（借鉴 Windows 注册表）
3 //
注册表
4 struct Registry
5 namespace: HashMap str, RegistryEntry
6 watchers: Vec Watcher
7 generations: GenerationManager
8
9
注册表项
10 struct RegistryEntry
11 path: str
12 value: Value
13 schema_id: SchemaID
14 access: AccessLevel
15 metadata: Metadata
```

### 3.2 访问控制

```
chym
1 enum AccessLevel
2 ring0_only  // 仅 ring0 可访问
3 ring1_plus  // ring1 及以上可访问
4 ring2_plus  // ring2 及以上可访问（需用户授权）
5 public      // 所有用户可读
```

### 3.3 读取操作

```
chym
1 ring1 fn read(path: str) -> Value
2 // 类型安全读取（编译时检查）
3 fn read[T: Schema](path: str) -> T
4
5 ring1 fn try_read(path: str) -> OptionValue
6 // 尝试读取，路径不存在返回 None
7 fn try_read[T: Schema](path: str) -> OptionT
```

### 3.4 写入操作

```
chym
1 ring1 fn write(path: str, value: Value) -> void
2 // 原子写入
3 fn write[T: Schema](path: str, value: T) -> void
4
5 ring1 fn compare_and_swap(path: str, old: Value, new: Value) -> bool
6 // CAS 操作，实现无锁并发
```

***

## 四、Schema 类型系统

### 4.1 设计来源

- NixOS：类型安全的配置系统
- macOSdefaults：schema 验证

### 4.2 Schema 定义

```
chym
1 ring1 module mych::registry::schema
2
类型安全 Schema（借鉴 NixOS）
3 //
基础 Schema Trait
4 trait Schema
5 fn id() -> SchemaID
6 fn validate(value: []u8) -> bool
7 fn default() -> Self
8
9
内置 Schema 类型
10 struct StringSchema { }
11 impl Schema for StringSchema { ... }
12
13 struct IntSchema { min: i64, max: i64 }
14 impl Schema for IntSchema { ... }
15
16 struct BoolSchema { }
17 impl Schema for BoolSchema { ... }
18
19 struct EnumSchema { variants: []str }
20 impl Schema for EnumSchema { ... }
```

### 4.3 Schema 注册

```
chym
1 ring1 fn register_schema[T: Schema](id: SchemaID) -> void
2 // 在系统启动时注册所有内置 Schema
3 fn init_schemas() -> []
4 return [
5 register_schema[StringSchema] SchemaID::("string"),
6 register_schema[IntSchema] SchemaID::("int"),
7 register_schema[BoolSchema] SchemaID::("bool"),
8 register_schema[EnumSchema] SchemaID::("enum"),
9 ]
```

### 4.4 编译时类型检查

```
chym
1 ring1 fn read[T: Schema](path: str) -> T
2 // 编译器确保类型安全
3 //
4 // 用法：
5 let port: i32 = registry::read("/apps/server/config/port")
6 let theme: str = registry::read("/apps/editor/config/theme")
```

***

## 五、注册变更监听

### 5.1 设计来源

- Android OnSharedPreferenceChangeListener

### 5.2 监听机制

```
chym
1 ring1 module mych::registry::watcher
2
注册变更监听（借鉴 Android OnSharedPreferenceChangeListener）
3 //
监听器
4 struct Watcher
5 id: WatcherID
6 path: str
7 callback: fn(new_value: Value)
8
9
注册监听
10 ring1 fn watch(path: str, callback: fn(Value)) -> WatcherID
11
12 // 示例：监听主题变更
13 registry::watch("/apps/com.chym.editor/config", fn(new_config) {
14 println!("配置已更新: {}", new_config)
15 })
```

### 5.3 与 Android SharedPreferences 对比

| 特性    | Android SharedPreferences  | MyCH 注册树      |
| ----- | -------------------------- | ------------- |
| 跨进程读取 | 需要重新加载整个文件                 | ✅ SOA 零拷贝直接映射 |
| 变更通知  | 需要手动注册监听器                  | ✅ 自动同步 + 回调   |
| 性能    | 每次读取需解析 XML                | ✅ 直接内存访问      |
| 一致性   | MODE\_MULTI\_PROCESS 有竞态问题 | ✅ 原子更新机制      |

***

## 六、声明式配置 + 世代管理

### 6.1 设计来源

- NixOS：声明式配置 + 原子世代切换
- Carchive：归档版本管理
- Windows：上次已知良好配置

### 6.2 世代管理

```
chym
1 ring1 module mych::registry::generation
2
借鉴 NixOS 的世代管理机制
3 //
系统世代
4 struct Generation
5 ID: u64
6 created_at: Timestamp
7 description: str
8 snapshot: ConfigSnapshot
9 is_active: bool
10
11
当前活跃世代（类似 NixOS /run/current-system）
12 var current_generation: Generation
13
14 //
声明式配置（借鉴 NixOS configuration.nix）
15 struct TargetState
16 services: ServiceConfig[]
17 apps: AppConfig[]
18 kernel_params: KernelConfig
```

### 6.3 创建新世代

```
chym
1 // 应用声明式配置
2 fn apply_target_state(target: TargetState) -> !GenerationID
3 // 创建新世代
4 let new_gen = Generation {
5 ID = generate_id(),
6 created_at = Timestamp::now(),
7 snapshot = compute_snapshot(target),
8 }
9 // 计算与当前配置的差异
10 let diff = compute_diff(current_generation.snapshot, new_gen.snapshot)
11
12 // 原子应用变更（借鉴 Carchive 的事务机制）
13 let tx = registry::begin_transaction("切换到新世代 { new_gen.ID}")
14 for变更 in diff {
15 registry::apply_change(tx, 变更).or_return?
16 }
17 tx.commit().or_return?
```

### 6.4 回滚到指定世代

```
chym
1 // 回滚到指定世代（借鉴 NixOS nixos-rebuild switch --rollback）
2 ring0 fn rollback_to_generation(ID: GenerationID) -> !void
3 let target_gen = generation_list.find(ID).or_return?
4
5 // 原子切换
6 current_generation.is_active = false
7 current_generation = target_gen
8 current_generation.is_active = true
9
10 // 应用配置
11 apply_generation_config(target_gen)
12
13 println!("已回滚到世代 { ID}")
```

### 6.5 列出所有世代

```
chym
1 // 列出所有世代（类似 NixOS nixos-rebuild list-generations）
2 ring1 fn list_generations() -> []GenerationInfo
3 return generation_list.map(fn(g) {
4 GenerationInfo {
5 ID = g.ID,
6 time = g.created_at,
7 description = g.description,
8 active = g.is_active
9 }
10 })
```

***

## 七、事务原子性

### 7.1 设计来源

- Carchive：归档原子替换
- 数据库：事务 ACID 特性

### 7.2 事务结构

```
chym
1 ring1 module mych::registry::transaction
2
借鉴数据库的事务机制
3 //
注册表事务
4 struct Transaction
5 ID: TransactionID
6 operations: Operation[]
7 rollback_snapshot: RegistrySnapshot
8 status: TransactionStatus
9
10 enum TransactionStatus
11 InProgress
12 Committed
13 RolledBack
```

### 7.3 事务操作

```
chym
1 // 开始事务
2 ring1 fn begin_transaction(desc: str) -> Transaction
3 return {
4 ID = generate_transaction_id(),
5 rollback_snapshot = registry::create_snapshot(),
6 status = TransactionStatus::InProgress
7 }
8
9 // 提交事务
10 ring0 fn commit_transaction(tx: Transaction) -> !void
11 // 原子性：要么全部成功，要么全部回滚
12 for op in tx.operations {
13 execute_operation(op).or_return?
14 }
15
16 // 持久化到磁盘
17 registry::sync_to_disk().or_return?
```

### 7.4 回滚事务

```
chym
1 // 回滚事务
2 ring0 fn rollback_transaction(tx: Transaction) -> void
3 registry::restore_snapshot(tx.rollback_snapshot)
4 tx.status = TransactionStatus::RolledBack
```

***

## 八、敏感数据加密存储

### 8.1 设计来源

- iOS：Keychain 加密机制
- Android：Keystore 系统
- macOS：Keychain Access

### 8.2 敏感配置项

```
chym
1 ring1 module mych::registry::secrets
2
借鉴 iOS Keychain 的加密存储
3 //
敏感配置项
4 struct SecretEntry
5 path: str
6 encrypted_data: []u8
7 access_control: AccessControlPolicy
```

### 8.3 写入敏感配置

```
chym
1 // 存储密码
2 ring1 fn store_password(service: str, username: str, password: str) -> !void
3 let path = "/users/{ current_user_id}/secrets/{ service}/{ username}"
4
5 // 使用系统密钥加密（借鉴 iOS Keychain）
6 let encrypted_data = crypto::encrypt(password, system_key)
7
8 registry::write_encrypted(path, encrypted_data)
```

### 8.4 读取敏感配置

```
chym
1 // 获取密码
2 ring1 fn get_password(service: str, username: str) -> !str
3 let path = "/users/{ current_user_id}/secrets/{ service}/{ username}"
4
5 let encrypted_data = registry::read_encrypted(path).or_return?
6
7 // 需要用户授权（借鉴 iOS Face ID / Touch ID）
8 if not auth::require_user_authentication("访问密码需要验证") {
9 return Err("用户拒绝授权")
10 }
11
12 return crypto::decrypt(encrypted_data, system_key)
```

***

## 九、纯文本存储格式

### 9.1 设计来源

- Linux：纯文本配置文件
- Git：版本控制友好格式

### 9.2 文件格式示例

```ini
1 # /apps/com.chym.editor/config.registry
2 # MyCH Registry File v1.0
3 # Schema: (0x7a3b9c2d1e4f5678)
4 # Generated: 2026-04-18T14:30:00Z
5 # Generation: 42
6
7 [meta]
8 schema_name = "editor.config"
9 version = 42
10 checksum = 0xabc123def456
11
12 [data]
13 # Chym 原生序列化格式，保持可读性
14 theme = "dark"
15 font_size = 14
16 auto_save_interval = 30000
17 GPU_acceleration = true
18 plugins = ["chym-lsp", "chym-debug", "chym-ai"]
19
20 [history]
21 # 内置修改历史
22 # theme: 2026-04-18T14:30:00Z = "light" -> "dark"
23 # font_size: 2026-04-17T10:00:00Z = 12 -> 14
```

***

## 十、API 设计总览

```chym
1 ring1 module mych::registry
2
3 // ========== 基础 API ==========
4
5 // 类型安全读取（借鉴 NixOS 类型系统）
6 fn read[T: Schema](path: str) -> !T
7
8 // 类型安全写入
9 fn write[T: Schema](path: str, value: T) -> !void
10
11 // 零拷贝映射（MyCH 特有）
12 fn map_as_soa[T: Schema](path: str) -> !soa_viewT
13
14 // ========== 事务 API ==========
15
16 // 开始事务
17 fn begin_transaction(desc: str) -> Transaction
18 fn commit_transaction(tx: Transaction) -> !void
19 fn rollback_transaction(tx: Transaction) -> void
20
21 // ========== 世代管理 API ==========
22
23 // 创建世代
24 fn create_generation(desc: str) -> !GenerationID
25
26 // 列出世代
27 fn list_generations() -> []GenerationInfo
28
29 // 回滚到世代
30 fn rollback_to_generation(ID: GenerationID) -> !void
31
32 // 清理旧世代
33 fn cleanup_old_generations(retain_count: u32) -> !void
34
35 // ========== 声明式 API ==========
36
37 // 应用目标状态
38 fn apply_target_state(target: TargetState) -> !GenerationID
39
40 // 计算差异
41 fn compute_diff(current: TargetState, target: TargetState) -> []Change
42
43 // ========== 敏感数据 API ==========
44
45 fn write_encrypted(path: str, data: []u8) -> !void
46 fn read_encrypted(path: str) -> ![]u8
47
48 // ========== 监听 API ==========
49
50 fn watch(path: str, callback: fn(new_value: []u8)) -> WatcherID
51 fn unwatch(watcher: WatcherID) -> void
52
53 // ========== Schema API ==========
54
55 fn register_schema[T: Schema]() -> SchemaID
56 fn validate_schema(data: []u8, SchemaID: SchemaID) -> !void
```

***

## 十一、文件系统布局

### 11.1 系统级注册表（ring0 管理）

```
/etc/mych/registry/          # ring0
├── system/
│   ├── kernel.registry      # 内核配置
│   ├── drivers.registry     # 驱动配置
│   ├── services.registry    # 服务配置
│   └── security.registry     # 安全策略
├── apps/                    # 全局应用配置
│   ├── com.chym.editor.registry
│   └── com.chym.server.registry
├── hardware/                # 硬件状态缓存
│   ├── cpu.registry
│   ├── memory.registry
│   └── devices.registry
└── schema/                  # Schema 定义文件
    └── *.schema
```

### 11.2 用户级注册表（ring1 应用）

```
~/.mych/registry/            # ring1
├── apps/                    # 用户应用配置
│   └── com.chym.editor/
│       ├── config.registry  # 主配置
│       ├── state.registry   # 运行状态
│       └── recent.registry  # 最近文件
├── users/
│   └── default/
│       ├── preferences.registry  # 用户偏好
│       └── secrets/              # 加密存储（借鉴 iOS Keychain）
│           └── passwords.registry.enc
└── generations/             # 世代存储（借鉴 NixOS）
    ├── gen-001.registry.snap
    ├── gen-002.registry.snap
    └── current -> gen-002.registry.snap  # 符号链接指向当前世代
```

***

## 十二、总结：MyCH 注册树的融合创新

### 12.1 借鉴来源汇总

| 特性          | 借鉴来源                            | MyCH 创新                           |
| ----------- | ------------------------------- | --------------------------------- |
| 统一命名空间      | Windows 注册表                     | 保持层次结构，改用路径语义                     |
| 纯文本存储       | Linux                           | 增加 SOA 二进制映射，兼顾可读与性能              |
| Schema 类型系统 | macOS + NixOS                   | Chym 编译时类型校验                      |
| 应用沙箱隔离      | iOS + Android                   | 双环权限模型，编译时强制                      |
| 世代管理        | NixOS                           | 简化学习曲线，保留原子回滚                     |
| 事务原子性       | Carchive + 数据库                  | 集成到注册表核心                          |
| 敏感数据加密      | iOS Keychain + Android Keystore | 与双环权限结合                           |
| 零拷贝共享       | MyCH SOA 特性                     | 解决 Android SharedPreferences 性能问题 |

### 12.2 最终优势对比

| 维度     | Windows | Linux | macOS | iOS | Android | NixOS  | MyCH 注册树 |
| ------ | ------- | ----- | ----- | --- | ------- | ------ | -------- |
| 统一命名空间 | ✅       | ❌ 分散  | ✅     | ✅   | ✅ 部分    | ✅      | ✅        |
| 类型安全   | ❌ 弱类型   | ❌ 弱类型 | ❌ 部分  | ✅   | ✅ 部分    | ✅      | ✅        |
| 人类可读   | ❌ 二进制   | ✅     | ✅ 部分  | ❌   | ❌ XML   | ❌ 部分   | ✅        |
| 原子更新   | ❌       | ❌     | ❌     | ✅   | ❌       | ✅      | ✅        |
| 版本控制   | ❌       | ❌ 手动  | ❌     | ❌   | ❌       | ✅      | ✅        |
| 跨进程共享  | ✅       | ❌ 需手动 | ❌     | ❌   | ❌ 低效    | ✅      | ✅ 零拷贝    |
| 安全隔离   | ACL 复杂  | 文件权限  | 沙箱    | ✅   | ✅       | ✅ 哈希隔离 | ✅ 双环     |
| 学习曲线   | 中       | 低     | 低     | 低   | 低       | 陡峭     | 低        |

***

# Chym 工具链中 chymSh（默认 Shell）与操作系统集成的文件关联设计

## 一、核心交互设计

每个 `.chym` 源文件在文件管理器中支持两种快捷操作：

| 右键菜单选项 | 执行动作       | 底层调用             | 适用场景           |
| ------ | ---------- | ---------------- | -------------- |
| 执⾏     | 直接运⾏程序     | `chym run <文件名>` | 快速验证、演示运行、生产部署 |
| 编辑     | 用 IDE 打开源码 | `chymCode <文件名>` | 代码开发、调试修改、学习研究 |

## 二、操作流程对比

### 2.1 "执⾏"流程（类似脚本语言体验）

```
用户右键点击 hello.chym
    │
选择 "执⾏"
    │
┌───────────────────────────────────────────────────────────────┐
│ chym run hello.chym                                           │
│                                                               │
│ 1. 检测文件语法                                               │
│ 2. 根据编译目标选择运行模式                                   │
│    - 默认：MyCH 宿主模式（WASM 沙箱，秒级启动）                │
│    - 若含 ring0 代码：提示切换到裸机模式                       │
│ 3. 即时编译 + 执行                                            │
│ 4. 输出结果到终端                                             │
└───────────────────────────────────────────────────────────────┘
    │
    ▼
Hello, MyCH!
```

终端显示示例：

```bash
$ chym run hello.chym
Hello, MyCH!
```

### 2.2 "编辑"流程（进入 chymCode IDE）

```
用户右键点击 hello.chym
    │
选择 "编辑"
    │
┌───────────────────────────────────────────────────────────────┐
│ chymCode hello.chym                                           │
│                                                               │
│ 1. 启动 GPU 加速编辑器                                        │
│ 2. 加载源码 + 语法高亮                                        │
│ 3. 启用 AI 辅助面板（@ai/@ima 可用）                          │
│ 4. 支持块内执行、实时协作                                     │
└───────────────────────────────────────────────────────────────┘
```

## 三、与其他语言工具的体验对比

| 维度   | Python          | 易语言         | Chym                  |
| ---- | --------------- | ----------- | --------------------- |
| 右键执行 | `python xxx.py` | ❌ 无（需编译后运行） | ✅ `chym run xxx.chym` |
| 右键编辑 | IDLE / VSCode   | 易语言 IDE     | ✅ chymCode（AI 增强）     |
| 执行模式 | 解释执行            | 编译后执行       | ✅ 即时编译执行              |
| 安全沙箱 | ❌ 无             | ❌ 无         | ✅ 默认在 MyCH 宿主沙箱中运行    |

## 四、配置实现方式

### 4.1 Linux/macOS（通过 `.desktop` 或 Finder 扩展）

```ini
1 # chym-file.desktop
2 [Desktop Entry]
3 Name=Chym Source File
4 Comment=Chym Programming Language Source
5 Exec=chym run %f
6 Icon=chym-icon
7 Type=Application
8 MimeType=application/x-chym;
9
10 # 编辑动作
11 Actions=edit;
12
13 [Desktop Action edit]
14 Name=编辑
15 Exec=chymCode %f
```

### 4.2 Windows（注册表关联）

```registry
1 ; .chym 文件关联
2 [HKEY_CLASSES_ROOT\.chym]
3 @="Chym.SourceFile"
4
5 [HKEY_CLASSES_ROOT\Chym.SourceFile\shell\run]
6 @="执⾏"
7 "Icon"="chym.exe,0"
8
9 [HKEY_CLASSES_ROOT\Chym.SourceFile\shell\run\command]
10 @="\"C:\\Program Files\\Chym\\bin\\chym.exe\" run \"%1\""
11
12 [HKEY_CLASSES_ROOT\Chym.SourceFile\shell\edit]
13 @="编辑"
14 "Icon"="chymCode.exe,0"
15
16 [HKEY_CLASSES_ROOT\Chym.SourceFile\shell\edit\command]
17 @="\"C:\\Program Files\\Chym\\bin\\chymCode.exe\" \"%1\""
```

## 五、与 chymSh 的联动

根据参考资料中 chymSh 的 HolyC 式即时编译特性，右键"执行"体验与之高度一致：

| 特性     | chymSh 交互式                           | 右键执行                     |
| ------ | ------------------------------------ | ------------------------ |
| 即时编译   | 代码直接输入即时执行                           | 双击或右键即时执行                |
| 无需构建步骤 | 无需编译                                 | 无需编译                     |
| 双环切换   | `/ring0` 或 `/ring1` 自动检测代码中的 ring 级别 | `.ring0` 或 `.ring1` 自动检测 |

## 六、设计优势总结

| 优势    | 说明                               |
| ----- | -------------------------------- |
| 低门槛   | 像运行 Python 脚本一样简单，无需手动编译         |
| 双入口分离 | "执行"专注运行，"编辑"专注开发，职责清晰           |
| 安全沙箱  | 默认宿主模式执行，即使恶意代码也不会影响系统           |
| AI 增强 | 编辑模式下可随时使用 `@ai` / `@ima` 获得智能辅助 |

***

这种设计让 Chym 语言在保持"类易语言低门槛"的同时，具备了比肩 Zig 的底层控制能力，并通过右键菜单实现了"一键运行、一键开发"的流畅体验。

***

# MyCH注册树借鉴Notion设计理念

> **备注**：由于 `MyCH注册树借鉴Notion设计理念_ima脑图.jpeg` 是图片格式，需要 OCR 识别。当前环境未安装 Tesseract OCR 工具，无法自动提取图片中的文字内容。建议手动使用 OCR 工具识别该脑图，或将其中的内容手动添加到相关章节。

***

*文档生成时间：2026-04-18*
*来源文件：*

- *MyCH 注册树系统设计说明书.pdf*
- *Chym 工具链中chymSh（默认 Shell）与操作系统集成的文件关联设计.pdf*
- *MyCH注册树借鉴Notion设计理念\_ima脑图.jpeg（待 OCR 识别）*

