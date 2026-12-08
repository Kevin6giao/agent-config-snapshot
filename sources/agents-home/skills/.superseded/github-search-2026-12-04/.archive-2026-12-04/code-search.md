# 代码搜索专用语法：symbol / path / content

> 从 SKILL.md 拆出。什么时候读：准备在某个仓库内搜代码（D 层），或 `symbol:` 结果量级离谱。

| 限定符 | 语义 | 实测 |
|---|---|---|
| `symbol:` | **只搜定义，不搜引用**。支持方法前缀 `Type.Method`（Go 用 `.`，Rust 用 `::`），支持正则 | gin 内 `New`：71 files → `symbol:New` **11 files**；`NewServer` 只有调用无定义：5 files → `symbol:NewServer` **0 files** |
| `path:` | glob：`*` 不跨 `/`、`?` 单字符、`**` 跨目录、`/` 前缀锚定开头 | `path:*.go` 1.6M；`path:"*.go"` → **0**（引号内 glob 失效） |
| `content:` | 只匹配内容，不匹配文件名 | `content:README.md` 44.2M vs 裸词 `README.md` 114M |

`symbol:` 语言白名单 21 种：Bash / C / C# / C++ / CodeQL / Elixir / Go / JSX / Java / JavaScript / Lua / PHP / Protobuf / Python / R / Ruby / Rust / Scala / Starlark / Swift / TypeScript。

**`symbol:` 必须配 `repo:` 或 `path:` 收窄**，否则量级没有意义：

```
symbol:/^Serve.*/ language:go repo:gin-gonic/gin   → 1 条（精确到函数）
symbol:Server.Serve language:go                    → 169k（方法前缀有效，但太宽）
symbol:NewServer language:go                       → 243k（不加 repo 等于没搜）
```

**按扩展名/文件名筛一律写 `path:`**：`path:*.go`、`path:**/main.go`。文档列了 `extension:` / `filename:`，实测在网页版 code 搜索里静默失效（基准 1 file → 加后 0 files）。

其余可用：`language:` `repo:` `user:` `org:` `enterprise:` `license:` `size:` `is:archived` `is:fork` `is:vendored` `is:generated`（注意 code 搜索里 fork 用 `is:fork` / `NOT is:fork`，不是 `fork:true`）。

## 硬上限（决定"能不能翻页挖"）

| 项 | 值 |
|---|---|
| 查询长度 | ≤ 1000 字符（普通搜索只有 256） |
| 结果条数 | **最多 100 条，5 页**，第 6 页不存在 |
| 排序 | **不支持 `sort:`**，写了明确报错 |
| 分支范围 | 只搜默认分支 |
| 索引范围 | 排除 vendored / generated；排除空文件与 >350 KiB；>1024 字符的行被截断；一行超 4096 字节且不止一行则整个文件排除；只收 UTF-8；二进制/PDF 不收；超大仓库可能没索引 |
| 同名内容 | `path:` 命中多个仓库里的相同文件时只显示少数几条，要点 **Show identical files** |

**结论：代码搜索是"定性"工具，不是"清点"工具。** 想穷尽就在仓库内翻文件（`t` 键 / blob URL），或 clone 下来用 codebase-memory。
