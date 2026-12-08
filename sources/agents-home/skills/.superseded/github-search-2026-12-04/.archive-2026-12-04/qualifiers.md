# 限定符与默认语义（实测校正版）

> 从 SKILL.md 拆出。什么时候读：拼查询前想确认某个限定符/默认行为，或结果明显不相关。
> 官方全量清单（repositories / issues+PR / discussions / code 新旧两版 / commits / users / packages / wikis / topics / **gists** / marketplace / 排序 / `environment:` / 硬上限）→ `official-qualifiers.md`。

## 5.1 四条最容易踩的默认语义

| 事实 | 实测证据 |
|---|---|
| 裸词只搜 **name + description + topics，不搜 README** | `pdf` 659k / `in:name,description` 654k / `in:readme` **5.8M** |
| 默认按**相关度**排，不是 star | 默认序 38.8k → 98.1k → 54.2k；`sort:stars` 后 200k → 157k → 120k |
| **fork 默认排除** | `pdf` 659k → `fork:true` 1.3M → `fork:only` 609k |
| **不支持完全匹配**，引号只是把短语粘成一个词 | 官方文档明写 "doesn't support exact matching" |

**想扩大召回就显式 `in:readme`——这是"找思路"最有用的一招**，别人的方案说明基本都在 README 和 docs 里。

## 5.2 高频限定符（覆盖 90% 场景）

| 场景 | 写法 |
|---|---|
| 找成熟项目 | `关键词 in:name,description stars:>1000 language:go pushed:>2025-01-01 sort:stars` |
| 找可贡献项目 | `language:go good-first-issues:>5 help-wanted-issues:>10 stars:>500 sort:updated` |
| 扩大召回进 README | `关键词 in:readme` |
| 找函数/类定义 | `symbol:/^Name.*/ language:go repo:owner/name`（**必须配 repo 或 path 收窄**） |
| 找用法示例 | `关键词 path:examples/ language:python NOT path:test` |
| 找设计文档 | `repo:owner/name path:docs/` 或 `关键词 path:*.md` |
| 找踩坑讨论 | `"报错原文" is:issue is:open sort:comments` |
| 只看 PR（排除 issue） | `关键词 type:pr is:merged repo:owner/name` |
| 找待审的 PR | `type:pr review:required is:open repo:owner/name` |
| 找别人等反馈的 PR | `type:pr review-requested:@me`（或 `user-review-requested:@me`） |
| 找人 / org | `in:login 关键词` / `type:org 关键词` |
| 找零碎脚本 | `gist.github.com/search?q=user:NAME 关键词` |
| 找官方包 | `type=registrypackages 关键词` |
| 查某次提交 | `repo:owner/name author:USER author-date:>2025-01-01` |

**全量参数表**（含 gists / marketplace / 排序全表 / `is:` 取值 / 文档与实测冲突）→ 本地快照 `official-qualifiers.md`，原始出处 https://docs.github.com/zh/search-github 。

## 5.3 布尔与正则

```
(language:ruby OR language:python) AND NOT path:"/tests/"
"fatal error" NOT path:__testing__
/sparse.*index/                 正则，内部 / 要转义 \/
/^App\/src\//                   锚定路径
/(?-i)True/                     区分大小写
```

- 部件之间**必须有空格**（括号内除外），少空格整段当普通文本
- 正则不支持 look-around
- 排序：仓库 `sort:stars`（**文档没写、实测有效**）/ `sort:updated`；issue `sort:comments` `sort:reactions` `sort:created` `sort:interactions`；commits `sort:author-date` `sort:committer-date`；**代码搜索不支持 `sort:`**（明确报错）。都可加 `-asc` / `-desc`
- `NOT` 只对字符串关键字生效，**对数字和日期无效**；数字/日期用 `-qualifier`
- `no:` 系列（`no:label` / `no:milestone` / `no:assignee` / `no:project` / `no:status`）**不能加 `-` 取反**
- `@me` / `@copilot` 只能跟在限定符后面，不能单独当搜索词
