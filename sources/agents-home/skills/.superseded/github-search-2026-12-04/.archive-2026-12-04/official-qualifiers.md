# GitHub 搜索语法全量参数表

> 来源：`docs.github.com/zh/search-github` 全部 21 个子页，直接取 `github/docs` 仓库 `content/search-github/` 的原始 markdown 逐行核对（中文页 HTML 有截断，以英文源为准）。二次全量核对：2026-12-04。
> 标记：**【文档】** 官方写的、我没单独验；**【实测】** 在真实 Chrome（你本机的登录态）里跑过，数字是当次结果数。
> 冲突以实测为准 —— 全部差异收在最后一节「文档 vs 实测」。
> 语义细节永远比这份表复杂，这份表负责"有没有这个参数、怎么拼"，判断结果对不对靠 `failures.md`。

## 目录：按 type 找参数节

| `type=` 值 | 参数节 | 能否全局搜 | 备注 |
|---|---|---|---|
| `repositories` | §1 | 能，**唯一适合全局的** | 裸词只搜 name+description+topics |
| `issues`（含 PR） | §2 | 勉强，先 `repo:`/`org:` 收窄 | 默认同时返回 issue 和 PR |
| `pullrequests`【实测】 | §2 | 同上 | 只要 PR：4.1M 条，"Pull request search results" |
| `discussions` | §3 | 勉强 | 同上 |
| `code` | §4 / §5 | **不能，必须带 `repo:`** | 结果上限 100 条、查询上限 1000 字符、不支持排序 |
| `commits` | §6 | 勉强 | 只搜默认分支 |
| `users` | §7 | 能 | 单复数写法都可，见 §17 |
| `packages` / `registrypackages`【实测】 | §8 | 能 | `registrypackages` 是官方链接里的写法，5.5k 条 |
| `wikis` | §9 | 勉强 | |
| `topics` | §10 | 能 | |
| `marketplace`【实测】 | §12 | 能，但结果区加载失败 | 只有筛选，没有限定符 |
| — | §11 gists | 独立域名 `gist.github.com/search` | 不在 `type=` 体系里 |
| — | §13 排序 / §14 环境前缀 / §15 文件查找器与搜索框层 / §16 硬上限 / §17 文档 vs 实测 | | |

**拼错的 `type=` 不报错，静默回落 `repositories`**【实测】：`type=user`（单数）→ 页面标题仍是 "Repository search results"，659k 条。看标题判断类型不可靠。

## 0. 通用语法（所有 type 通用）

| 语法 | 语义 | 示例 |
| --- | --- | --- |
| `>n` / `>=n` / `<n` / `<=n` | 大于 / 大于等于 / 小于 / 小于等于某个数值 | `cats stars:>1000` |
| `n..n` | 范围，第一个是最低价、第二个是最高价 | `cats stars:10..50` |
| `n..*` / `*..n` | 只给一端，等价于 `>=n` / `<=n` | `cats stars:10..*` 等效 `stars:>=10` |
| `YYYY-MM-DD` | 日期，必须 ISO8601 | `cats created:>2016-04-29` |
| `YYYY-MM-DD..YYYY-MM-DD` | 日期范围 | `cats pushed:2016-04-30..2016-07-04` |
| `YYYY-MM-DDTHH:MM:SS+00:00` | 日期 + 时分秒 + UTC 时差 | `cats created:2017-01-01T01:00:00+07:00..2017-03-01T15:30:15+07:00` |
| `…T…Z` | `Z` 表示 UTC 零时差 | `cats created:2016-03-21T14:11:00Z..2016-04-07T20:45:00Z` |
| `-qualifier` | 排除该限定符匹配的结果（前缀减号 = NOT） | `cats stars:>10 -language:javascript` |
| `NOT` | 排除含某关键字的结果；**只对字符串关键字生效，不适用数字/日期** | `hello NOT world` |
| `"..."` | 含空格的查询必须加引号 | `cats NOT "hello world"`、`build label:"bug fix"` |
| `QUALIFIER:USERNAME` | 需要用户名的限定符填任意有效用户名 | `author:nat` |
| `QUALIFIER:@me` | 当前用户；只能和限定符一起用，不能单独作搜索词 | `is:issue assignee:@me` |
| `QUALIFIER:@copilot` | 指代 Copilot；同样不能单独作搜索词 | `is:pr reviewed-by:@copilot` |

**搜索本身不支持完全匹配（exact match）**【文档】——别指望引号让结果变精确，它只是把带空格的短语粘成一个词。GitHub Pages 站点不可搜（源码在默认分支时可以用代码搜索命中）。索引是 ElasticSearch 集群，每次 push 重建；issue/PR 在创建或修改时入索引。

## 1. repositories

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `in:name` | 只在仓库名中搜；省略 `in` 时默认搜名称、说明、主题 | `jquery in:name` |
| `in:description` | 只在仓库说明中搜 | `jquery in:name,description` |
| `in:topics` | 只在主题标签中搜 | `jquery in:topics` |
| `in:readme` | 只在 README 内容中搜 | `jquery in:readme` |
| `repo:owner/name` | 精确指定单个仓库 | `repo:octocat/hello-world` |
| `user:USERNAME` | 某用户拥有的仓库 | `user:defunkt forks:>=100` |
| `org:ORGNAME` | 某组织拥有的仓库 | `org:github` |
| `size:n` | 仓库大小（KB），支持 >、<、范围 | `size:50..120`、`size:<50`、`size:>=30000` |
| `followers:n` | 仓库关注者数，支持 >=、范围 | `node followers:>=10000`、`styleguide linter followers:1..10` |
| `forks:n` | fork 数，支持 >、<、范围 | `forks:>=205`、`forks:<90`、`forks:10..20` |
| `stars:n` | 星标数，支持 >、<、范围 | `stars:500`、`stars:10..20 size:<1000` |
| `created:YYYY-MM-DD` | 创建时间 | `webos created:<2011-01-01` |
| `pushed:YYYY-MM-DD` | 最近一次推送时间（任意分支最近提交） | `css pushed:>2013-02-01` |
| `language:LANGUAGE` | 仓库主要语言 | `rails language:javascript` |
| `topic:TOPIC` | 按主题筛选仓库 | `topic:jekyll` |
| `topics:n` | 仓库带有的主题数量，支持 >、范围 | `topics:5`、`topics:>3` |
| `license:LICENSE_KEYWORD` | 许可证关键字或许可证族 | `license:apache-2.0` |
| `is:public` | 只搜公共仓库 | `is:public org:github` |
| `is:internal` | 只搜你能访问的内部仓库（**GHES / GHEC 才有**） | `is:internal test` |
| `is:private` | 只搜有权限访问的私有仓库 | `is:private pages` |
| `props.PROPERTY:VALUE` | 按组织自定义属性筛选；**必须限定在单个组织内，否则被忽略** | `org:github props.environment:production` |
| `mirror:true` / `mirror:false` | 是否为他处托管的镜像 | `mirror:true GNOME` |
| `template:true` / `template:false` | 是否模板仓库 | `template:true GNOME` |
| `archived:true` / `archived:false` | 是否已存档 | `archived:true GNOME` |
| `good-first-issues:>n` | 带 `good-first-issue` 标签的 issue 数超过 n | `javascript good-first-issues:>2` |
| `help-wanted-issues:>n` | 带 `help-wanted` 标签的 issue 数超过 n | `react help-wanted-issues:>4` |
| `is:sponsorable` | 所有者有 GitHub Sponsors 配置文件 | `is:sponsorable` |
| `has:funding-file` | 含 `FUNDING.yml` | `has:funding-file` |
| `deployable:true` | 虚拟仓库中存在活动的**存储记录** | `deployable:true` |
| `deployed:true` | 虚拟仓库中存在活动的**部署记录** | `deployed:true` |
| `fork:true` / `fork:only` | 结果含 fork / 只返回 fork（默认排除 fork） | `case pushed:>=2013-03-06 fork:only` |

fork 三个写法的分工【文档】：`fork:true` 含 fork，`fork:only` 只要 fork，两者只对 **repository 和 code 搜索**有效；**新版代码搜索里用 `is:fork`**，排除用 `NOT is:fork`。`forks:>500 fork:only` 可以叠加。

## 2. issues / pull requests

默认同时返回 issue 和 PR。要只要其中一种用 `type:pr` / `type:issue`（或 `is:pr` / `is:issue`）。

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `type:pr` / `type:issue` | 只返回 PR / 只返回 issue | `cat type:pr`、`github commenter:defunkt type:issue` |
| `is:pr` / `is:issue` | 同上，`is` 写法 | `event is:pr`、`is:issue label:bug is:closed` |
| `in:title` | 只在标题中搜；省略 `in` 时搜标题、正文、评论 | `warning in:title` |
| `in:body` | 只在正文中搜 | `error in:title,body` |
| `in:comments` | 只在评论中搜 | `shipit in:comments` |
| `user:USERNAME` | 同 repositories | `user:defunkt ubuntu` |
| `org:ORGNAME` | 同 repositories | `org:github` |
| `repo:USERNAME/REPOSITORY` | 同 repositories | `repo:mozilla/shumway created:<2012-03-01` |
| `state:open` / `state:closed` | 打开 / 关闭状态 | `libraries state:open mentions:vmg`、`design state:closed in:body` |
| `is:open` / `is:closed` | 同上，`is` 写法 | `performance is:open is:issue`、`android is:closed` |
| `is:archived` | 已归档的 PR（需 triage 及以上权限可见） | `is:archived is:pr spam` |
| `is:queued` | 当前排队等待合并的 PR | `is:queued` |
| `is:merged` / `is:unmerged` | 已合并 / 未合并（含开着或关闭未合并） | `bugfix is:pr is:merged`、`error is:unmerged` |
| `reason:completed` | 关闭原因为「已完成」 | `libraries is:closed reason:completed` |
| `reason:"not planned"` | 关闭原因为「未计划」 | `libraries is:closed reason:"not planned"` |
| `status:STATUS` | 按议题状态（**只匹配 issue，不匹配 PR**）；含空格的状态名加引号 | `repo:octo-org/octo-repo is:issue status:"In progress"` |
| `status:pending` / `status:success` / `status:failure` | PR 的提交（CI）状态，与 issue 状态共用 `status` 名 | `language:go status:pending`、`is:open status:success finally in:body` |
| `category:CATEGORY` | 状态类别：`backlog`/`planned`/`started`/`completed`/`not-planned`/`duplicate`；**只吃类别键，且接受 `not_planned` 拼法** | `org:octo-org is:issue category:started`、`category:not-planned`、`category:not_planned` |
| `-status:STATUS` | 排除某状态（含没有状态的 issue） | `org:octo-org is:issue is:open -status:Backlog` |
| `has:status` | 只返回有状态的 issue | `repo:octo-org/octo-repo is:issue has:status` |
| `no:status` | 只返回没有状态的**打开** issue；已关闭 issue 永不匹配 `no:status` | `repo:octo-org/octo-repo is:issue no:status` |
| `is:public` / `is:internal` / `is:private` | 仓库可见性 | `is:public`、`is:private cupcake` |
| `author:USERNAME` | 某人创建 | `cool author:gjtorikian` |
| `author:@me` | 自己创建 | `author:@me is:pr` |
| `author:app/USERNAME` | 某集成账号创建 | `author:app/robot` |
| `-author:app/USERNAME` | 排除某集成账号创建 | `-author:app/robot` |
| `assignee:USERNAME` | 指派给某人 | `assignee:vmg repo:libgit2/libgit2` |
| `assignee:*` | 指派给任意人；**只在单个仓库内有效** | `is:open is:issue assignee:*` |
| `mentions:USERNAME` | 提及某人 | `resque mentions:defunkt` |
| `team:ORGNAME/TEAMNAME` | 提及某团队（限你所属组织） | `team:jekyll/owners`、`team:myorg/ops is:open is:pr` |
| `commenter:USERNAME` | 含某人的评论 | `github commenter:defunkt org:github` |
| `involves:USERNAME` | 涉及某人 = `author` / `assignee` / `mentions` / `commenter` 的 OR | `involves:defunkt involves:jlord` |
| `linked:pr` | 通过关闭引用链接到 PR 的 issue | `repo:desktop/desktop is:open linked:pr` |
| `linked:issue` | 链接到（可能已关闭的）issue 的 PR | `repo:desktop/desktop is:closed linked:issue` |
| `-linked:pr` / `-linked:issue` | 反向排除 | `repo:desktop/desktop is:open -linked:pr` |
| `label:LABEL` | 按标签；多个 `label:` 是 AND | `label:"help wanted" language:ruby`、`label:bug label:resolved` |
| `label:LABEL,LABEL` | 逗号是 OR | `label:bug,resolved` |
| `milestone:MILESTONE` | 属于某里程碑 | `milestone:"bug fix"` |
| `project:PROJECT_NUMBER` | 关联某项目（编号在项目 URL 末尾） | `project:github/57` |
| `SHA` | 裸 SHA 前缀（≥7 位）匹配含该提交的 PR | `e1109ab`、`0eff326d6213c is:merged` |
| `head:HEAD_BRANCH` | PR 来源分支 | `head:change is:closed is:unmerged` |
| `base:BASE_BRANCH` | PR 目标分支 | `base:gh-pages` |
| `language:LANGUAGE` | 仓库语言 | `language:ruby state:open` |
| `comments:n` | 评论数，支持 >、范围 | `state:closed comments:>100`、`comments:500..1000` |
| `interactions:n` | 交互数（反应 + 评论），支持 >、范围 | `interactions:>2000`、`interactions:500..1000` |
| `reactions:n` | 反应数，支持 >、范围 | `reactions:>1000`、`reactions:500..1000` |
| `draft:true` / `draft:false` | 草稿 PR / 已可审阅的 PR | `draft:true` |
| `review:none` | 尚未被审阅 | `type:pr review:none` |
| `review:required` | 合并前需要审阅 | `type:pr review:required` |
| `review:approved` | 已被批准 | `type:pr review:approved` |
| `review:changes_requested` | 审阅者要求修改 | `type:pr review:changes_requested` |
| `reviewed-by:USERNAME` | 某人审阅过（含 `@copilot`） | `type:pr reviewed-by:gjtorikian`、`reviewed-by:@copilot` |
| `review-requested:USERNAME` | 请求某人审阅（审阅后不再列出） | `type:pr review-requested:benbalter` |
| `review-involves:USERNAME` | 某人参与审阅（直接请求、团队被请求、已审阅都算，审阅后仍保留） | `type:pr review-involves:gjtorikian` |
| `user-review-requested:@me` | 直接请求你审阅 | `type:pr user-review-requested:@me` |
| `team-review-requested:TEAMNAME` | 团队被请求审阅 | `type:pr team-review-requested:github/docs` |
| `team-review-requested-user:USERNAME` | 某人所在团队被请求审阅（不含直接请求该人的） | `type:pr team-review-requested-user:benbalter` |
| `created:YYYY-MM-DD` | 创建时间 | `language:c# created:<2011-01-01 state:open` |
| `updated:YYYY-MM-DD` | 最近更新 | `weird in:body updated:>=2013-02-01` |
| `closed:YYYY-MM-DD` | 关闭时间 | `language:swift closed:>2014-06-11` |
| `merged:YYYY-MM-DD` | PR 合并时间 | `language:javascript merged:<2011-01-01` |
| `archived:true` / `archived:false` | 是否已存档 | `archived:true GNOME` |
| `is:locked` / `is:unlocked` | 对话是否已锁定 | `code of conduct is:locked is:issue archived:false` |
| `no:label` | 没有任何标签；**`no:` 系列不能加 `-` 取反** | `priority no:label` |
| `no:milestone` | 不属于任何里程碑 | `sprint no:milestone type:issue` |
| `no:assignee` | 没有受理人 | `important no:assignee language:java type:issue` |
| `no:project` | 没有关联项目 | `build no:project` |

状态语义补丁【文档】：**打开且无状态的 issue 只匹配 `no:status`**，不匹配 `status:Backlog` / `category:backlog`；**已关闭的 issue 永远匹配其关闭原因对应的状态**（完成=Done、未计划=Not planned、重复=Duplicate），且永不匹配 `no:status`。

**10,000 仓库硬门槛**【文档】：若能访问超过 10,000 个仓库的 PR，必须把查询限定到某个 org / 个人账号 / 仓库，否则看不到结果。

## 3. discussions

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `in:title` | 只在标题中搜；省略 `in` 时搜标题、正文、评论 | `welcome in:title` |
| `in:body` | 只在正文中搜 | `onboard in:title,body` |
| `in:comments` | 只在评论中搜 | `thanks in:comments` |
| `user:USERNAME` | 同 repositories | `user:octocat feedback` |
| `org:ORGNAME` | 同 repositories | `org:github` |
| `repo:USERNAME/REPOSITORY` | 同 repositories | `repo:nodejs/node created:<2021-01-01` |
| `is:open` / `is:closed` | 打开 / 关闭 | `is:discussion performance is:open`、`android is:closed` |
| `is:answered` / `is:unanswered` | 已回答 / 未回答 | `is:discussion performance is:answered`、`android is:unanswered` |
| `is:locked` / `is:unlocked` | 已锁定 / 未锁定 | `"code of conduct" is:locked is:discussion` |
| `is:public` / `is:internal` / `is:private` | 仓库可见性 | `is:public`、`is:private tiramisu` |
| `author:USERNAME` | 某人创建 | `cool author:octocat` |
| `commenter:USERNAME` | 含某人评论 | `github commenter:becca org:github` |
| `answered-by:USERNAME` | 某人的评论被标为答案 | `cool answered-by:octocat` |
| `involves:USERNAME` | 涉及某人 = `author` / `mentions` / `commenter` 的 OR | `involves:becca involves:octocat` |
| `comments:n` | 评论数，支持 >、范围 | `comments:>100`、`comments:500..1000` |
| `created:YYYY-MM-DD` | 创建时间 | `created:>2020-11-15` |
| `updated:YYYY-MM-DD` | 最近更新 | `weird in:body updated:>=2020-02-01` |
| `category:CATEGORYNAME` | 讨论类别 | `category:Ideas` |
| `label:"LABEL NAME"` | 讨论标签 | `label:"Product Feedback"` |

## 4. code（GitHub 代码搜索，当前语法，`type=code`）

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `repo:owner/name` | 限定仓库，**必须写全名**；多个用 `OR`；不支持部分匹配或正则 | `repo:github-linguist/linguist`、`repo:github-linguist/linguist OR repo:tree-sitter/tree-sitter` |
| `org:ORGNAME` | 组织内文件；不支持部分匹配或正则 | `org:github` |
| `user:USERNAME` | 个人账号内文件；同上 | `user:octocat` |
| `enterprise:ENTERPRISE` | 企业内文件，只含企业拥有的组织仓库，**不含用户仓库** | `enterprise:octocorp` |
| `language:LANGUAGE` | 语言 | `language:ruby OR language:cpp OR language:csharp` |
| `license:LICENSE_KEYWORD` | 许可证或许可证族 | `license:MIT` |
| `path:PATH` | 路径任意位置命中；支持有限 glob 与正则 | `path:unit_tests`、`path:*.txt`、`path:/src/**/*.js`、`path:*.a?c`、`path:/(^|\/)README\.md$/` |
| `path:"file?"` | 带引号禁用 glob，只匹配字面文本 | `path:"file?"` |
| `symbol:SYMBOL` | 只搜符号**定义**，不搜引用；Tree-sitter；支持正则与方法前缀 | `language:go symbol:WithContext`、`language:rust symbol:/^String::to_.*/` |
| `content:TERM` | 只匹配文件内容，不匹配路径 | `content:README.md` |
| `is:archived` | 已存档仓库；可 `NOT` 反转 | `path:/^MIT.txt$/ is:archived`、`log4j NOT is:archived` |
| `is:fork` | fork 仓库；可 `NOT` 反转 | `log4j NOT is:fork`、`android language:java is:fork` |
| `is:vendored` | 被检测为 vendored（供应）的内容 | `is:vendored` |
| `is:generated` | 被检测为生成的内容 | `is:generated` |
| `AND` / `OR` / `NOT` | 布尔；相邻空格词默认 AND；可括号嵌套（嵌套里可以写多个 repo，如 `(repo:a/b OR repo:c/d)`） | `sparse OR index`、`"fatal error" NOT path:__testing__`、`(language:ruby OR language:python) AND NOT path:"/tests/"` |
| `"..."` | 完全匹配字符串（含空格） | `"sparse index"`、`path:git language:"protocol buffers"` |
| `/.../` | 正则，可用于裸词与多数限定符；**不支持 look-around 断言** | `/sparse.*index/`、`/^App\/src\//` |
| `\\` / `\"` | 转义反斜杠与引号，可在引号外使用；其他转义序列不识别（正则除外，如 `\n`） | `"name = \"tensorflow\""` |
| `/(?-i).../` | 关闭大小写忽略，做区分大小写搜索（默认不区分） | `/(?-i)True/` |

硬上限【文档】**+ 实测一致**：查询 ≤ 1000 字符；**结果最多 100 条（5 页）**；**不支持 `sort:`**；只搜默认分支；`path:` 命中"内容相同的多个仓库里的同一文件"时只显示少数几条，要点 Show identical files 展开。

## 5. code（旧版语法，仅 REST 搜索代码端点）

新版网页 code 搜索已不用这套；只在调 REST API 时参照。

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `in:file` | 只在文件内容中搜；省略 `in` 时只搜内容 | `octocat in:file` |
| `in:path` | 只在文件路径中搜 | `octocat in:path` |
| `in:file,path` | 内容或路径任一命中 | `octocat in:file,path` |
| `user:USERNAME` | 某用户仓库中的代码 | `user:github extension:rb` |
| `org:ORGNAME` | 某组织仓库中的代码 | `org:github extension:js` |
| `repo:USERNAME/REPOSITORY` | 某仓库中的代码 | `repo:mozilla/shumway extension:as` |
| `path:/` | 只要仓库根目录下的文件 | `octocat filename:readme path:/` |
| `path:DIRECTORY` | 该目录及其任意子目录 | `form path:cgi-bin language:perl` |
| `path:PATH/TO/DIRECTORY` | 同上，多级路径建议加引号 | `console path:"app/public" language:javascript` |
| `language:LANGUAGE` | 语言（名称或别名） | `element language:xml size:100` |
| `size:n` | 命中代码所在文件的字节大小，支持 >、<、范围 | `function size:>10000 language:python` |
| `filename:FILENAME` | 特定文件名 | `filename:linguist`、`filename:.vimrc commands` |
| `extension:EXTENSION` | 特定扩展名 | `form path:cgi-bin extension:pm` |

旧版限制【文档】：必须登录才能跨全部公共仓库搜代码；只有默认分支被索引；只搜 <384 KB 的文件；私有仓库最多搜 4,000 个（取你有权访问的前 10,000 个私有仓库中最近更新的）；只有 <500,000 个文件的仓库可搜；只有活跃或去年进过结果的仓库可搜；已存档仓库不可搜；除 `filename` 外必须至少含一个搜索词；`.,:;/\`'"=*!?#$&+^|~<>(){}[]@` 这些字符被忽略，不能当通配符。GHES 上传星星数少于父仓库的 fork 不索引。

## 6. commits

只搜**默认分支**。

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `author:USERNAME` | 按提交作者账号 | `author:defunkt` |
| `committer:USERNAME` | 按提交者账号 | `committer:defunkt` |
| `author-name:NAME` | 按作者姓名 | `author-name:wanstrath` |
| `committer-name:NAME` | 按提交者姓名 | `committer-name:wanstrath` |
| `author-email:EMAIL` | 按作者完整邮箱 | `author-email:chris@github.com` |
| `committer-email:EMAIL` | 按提交者完整邮箱 | `committer-email:chris@github.com` |
| `author-date:YYYY-MM-DD` | 创作日期，支持 >、<、范围 | `author-date:<2016-01-01` |
| `committer-date:YYYY-MM-DD` | 提交日期，支持 >、<、范围 | `committer-date:>2016-01-01` |
| `merge:true` / `merge:false` | 是否合并提交 | `merge:true`、`merge:false` |
| `hash:HASH` | 指定提交哈希 | `hash:124a9a0ee1d8f1e15e833aff432fbb3b02632105` |
| `parent:HASH` | 父提交为指定哈希 | `parent:124a9a0ee1d8f1e15e833aff432fbb3b02632105` |
| `tree:HASH` | 引用指定 git 树哈希 | `tree:99ca967` |
| `user:USERNAME` | 同 repositories | `gibberish user:defunkt` |
| `org:ORGNAME` | 同 repositories | `test org:github` |
| `repo:USERNAME/REPO` | 同 repositories | `language repo:defunkt/gibberish` |
| `is:public` / `is:internal` / `is:private` | 仓库可见性 | `is:public`、`is:internal` |
| `is:merged` | 合并提交（等价 `merge:true` 的语义方向） | `is:merged` |

## 7. users

默认同时返回个人账号和组织。

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `type:user` / `type:org` | 只返回个人 / 只返回组织 | `mike in:name created:<2011-01-01 type:user`、`data in:email type:org` |
| `user:name` | 限定个人账号名称 | `user:octocat` |
| `org:name` | 限定组织账号名称 | `org:electron type:user` |
| `in:login` | 只在用户名中搜；省略 `in` 时只搜用户名和邮箱 | `kenya in:login` |
| `in:name` | 只在真实姓名中搜 | `bolton in:name` |
| `in:fullname` | 在全名中搜 | `jenny language:javascript in:fullname` |
| `fullname:firstname lastname` | 按全名匹配；**对空格敏感** | `fullname:nat friedman` |
| `in:email` | 只在公开邮箱中搜；出于隐私不能按邮箱域名搜 | `data in:email` |
| `repos:n` | 拥有的仓库数，支持 >、范围 | `repos:>9000`、`bert repos:10..30` |
| `location:LOCATION` | 资料里的位置 | `repos:1 location:iceland` |
| `language:LANGUAGE` | 用户仓库的主要语言 | `language:javascript location:russia` |
| `created:YYYY-MM-DD` | 账号创建（加入）时间 | `created:<2011-01-01`、`created:>=2013-05-11`、`created:2010-01-01..2011-01-01 john in:login` |
| `followers:n` | 关注者数，支持 >=、范围 | `followers:>=1000`、`sparkle followers:1..10` |
| `is:sponsorable` | 有 GitHub Sponsors 资料 | `is:sponsorable` |

## 8. packages

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `user:USERNAME` | 归属于某用户的包 | `user:codertocat` |
| `org:ORGNAME` | 归属于某组织的包 | `org:github` |
| `is:public` / `is:private` | 公共包 / 私有包 | `is:public angular`、`is:private php` |

## 9. wikis

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `user:USERNAME` | 某用户仓库中的 wiki 页 | `user:defunkt` |
| `org:ORGNAME` | 某组织仓库中的 wiki 页 | `org:github` |
| `repo:USERNAME/REPOSITORY` | 某仓库中的 wiki 页 | `repo:defunkt/gibberish` |
| `in:title` | 只在标题中搜；省略时标题和正文都搜 | `usage in:title` |
| `in:body` | 只在正文中搜 | `installation in:body` |
| `updated:YYYY-MM-DD` | 最近更新，支持 >、<、范围 | `usage updated:>2016-01-01` |

## 10. topics

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `is:curated` | 社区成员补充过说明/徽标的主题 | `is:curated javascript` |
| `is:featured` | 在 github.com/topics 提供、关联仓库最多 | `is:featured javascript` |
| `is:not-curated` | 没有额外信息的主题 | `is:not-curated javascript` |
| `is:not-featured` | 未在 topics 首页提供 | `is:not-featured javascript` |
| `repositories:n` | 关联仓库数，支持 >、<、范围 | `repositories:>5000` |
| `created:YYYY-MM-DD` | 主题创建时间 | `serverless created:>2019-01-01` |
| `topic:TOPIC` | 反查关联该主题的仓库（见 §1） | `topic:jekyll` |

## 11. gists（独立域名，`type=` 体系之外）

入口是 `https://gist.github.com/search?q=<查询串>`【实测可用】。默认**搜文件内容**。没有 `type=` 参数，也没有 `h2.sr-only` 计数——计数在 **`h3`** 里，文本形如 `534,349 gist results`。

| 限定符 | 语义 | 示例 |
| --- | --- | --- |
| `>n` | 星标数大于 n | `cat stars:>100` |
| `user:USERNAME` | 某人创建的全部 gist | `user:octocat` |
| `anon:true` | 把匿名 gist 也纳入结果 | `cat anon:true` |
| `NOT` | 排除含该词的结果 | `NOT cat` |
| `fork:only` | 只返回 fork 出来的 gist/repo | `cat fork:only` |
| `filename:FILENAME` | 含某文件的 gist | `filename:.bashrc` |
| `language:LANGUAGE` | 含某语言文件的 gist | `cat language:html` |
| `extension:EXTENSION` | 含某扩展名文件的 gist | `join extension:coffee` |
| `size:>n` | 命中内容所在文件大于（n 为 KB 量级，官方示例 1000 ≈ 1 MB） | `system size:>1000` |

## 12. marketplace

**没有任何搜索限定符**，只能搜索 + 左侧筛选（两处入口：Marketplace 站内搜索、全站搜索结果左侧 Filter 栏的 Marketplace）。

`type=marketplace`【实测】页面存在（标题 "Marketplace search results"），但结果区渲染失败、`body.innerText` 只有 `Unable to load page. Please reload page and try again`，也没有 `[data-testid=results-list]`。**别把它当数据源**，要查 Action/App 直接开 `https://github.com/marketplace?query=<词>`。

## 13. 排序 `sort:`

结果页的「Sort」下拉能给 **relevance / stars / forks / 最近更新** 排序；要用下面这些键就得写 `sort:`。带 `-desc` 等同不带后缀（默认降序），`-asc` 升序。

| type | 可用排序键 |
|---|---|
| issues / pull requests / discussions | `sort:comments`、`sort:created`、`sort:updated`、`sort:relevance`、`sort:interactions`、`sort:reactions` |
| issues / pull requests（反应细分） | `sort:reactions-+1`、`sort:reactions--1`、`sort:reactions-smile`、`sort:reactions-tada`、`sort:reactions-heart`、`sort:reactions-thinking_face`、`sort:reactions-rocket`、`sort:reactions-eyes`（按 👍 / 👎 / 😄 / 🎉 / ❤️ / 🤔 / 🚀 / 👀 单一反应数） |
| commits | `sort:author-date`、`sort:committer-date` |
| repositories | 文档只给 `sort:updated`；**实测 `sort:stars` / `sort:stars-desc` 也有效**（见 §17），`sort:forks` 同理试 |
| code | **无**，明确报错 |

示例：`org:github sort:comments`、`org:github sort:reactions-+1-desc`、`feature org:github sort:author-date-asc`、`feature sort:updated`。

## 14. 环境前缀 `environment:`（GHES 统一搜索）

只在 GitHub Enterprise Server 配好 unified search 时有意义：`environment:local` 只搜 GHES 本机，`environment:github` 只搜 github.com / 数据驻留站点。

**在 github.com 上写这个前缀 = 0 结果**【实测：`pdf environment:local type=repositories` → 0 results】。0 结果别当"没人做过"，先看你有没有在私有环境里拼这个参数。

## 15. 文件查找器与搜索框层功能（都不是限定符，但同一条路）

**仓库内找文件**用 "Go to file" / 快捷键 **`t`**，比代码搜索快且不受索引限制。

默认排除这些目录：`.git`、`.hg`、`.sass-cache`、`.svn`、`build`、`dot_git`、`log`、`tmp`、`vendor`。要它们出现就在仓库根写 `.gitattributes`，用递归 glob 关掉 `linguist-generated`：

```text
build/** linguist-generated=false
```

`**` 必须写，复杂子目录覆盖不支持。

**搜索框层**（不进结果页也能用）：

| 入口 | 干什么 |
|---|---|
| `saved:`（在搜索框里输入） | 打开"已保存搜索"管理面板；可新建/编辑/删除，点击即把查询填回搜索框 |
| 搜索框下拉 | 按类别给建议：最近搜索、可访问的仓库/团队/项目、已保存查询；继续输入会给更具体的补全（可直接跳到代码文件） |
| `github.com/search` / `github.com/search/advanced` | 可视化拼查询：填表单时顶栏搜索串自动生成——**当语法生成器用最省事** |
| `repo:OWNER/REPO <问题>` + **Ask Copilot**（仓库页按 `/` 聚焦搜索框） | 让 Copilot 直接回答"这个仓库干什么 / 鉴权在哪实现"这类问题，不用翻文件 |
| 移动端 | 同语法，另可从首页直接搜代码 |

代码搜索的索引范围：你拥有的仓库 + 你是成员的组织仓库（public / private / internal 都含），**fork 同样被索引**；只有有权限的人能看到自己的代码出现在结果里。

## 16. 硬上限与限制（全量）

| 项 | 上限 | 来源 |
|---|---|---|
| 任意查询长度 | >256 字符不支持（**静默截断**，实测 252→147 条、302→140 条） | 文档 + 实测 |
| 布尔运算符 | 不能超过 5 个 `AND` / `OR` / `NOT` | 文档 + 实测 |
| 单个查询运行时长 | 有超时，超时就返回"超时前找到的全部匹配"并提示；**不代表结果为空，只代表没搜完** | 文档 |
| code 搜索查询长度 | ≤ 1000 字符 | 文档 |
| code 搜索结果数 | **最多 100 条 / 5 页** | 文档 |
| code 搜索排序 | 不支持 `sort:`（明确报错） | 文档 + 实测 |
| code 搜索索引 | 只默认分支；排除 vendored / generated；排除空文件与 >350 KiB 文件；>1024 字符的行被截断；>4096 字节的行多于一行就被排除；只收 UTF-8；二进制/PDF 不收；超大仓库可能未索引；不支持穷尽搜索 | 文档 |
| issue/PR 搜索 | 能访问 >10,000 个仓库的 PR 时必须限定 org / 账号 / 仓库 | 文档 |
| `assignee:*` | 只在单仓库查询内生效 | 文档 |
| `props.` | 不限定单个组织时被忽略 | 文档 |
| `no:` 系列 | 不能加 `-` 取反 | 文档 |
| `symbol:` 语言 | Bash、C、C#、C++、CodeQL、Elixir、Go、JSX、Java、JavaScript、Lua、PHP、Protocol Buffers、Python、R、Ruby、Rust、Scala、Starlark、Swift、TypeScript | 文档 |
| 正则 | 不支持 look-around 断言 | 文档 |
| commits | 只搜默认分支 | 文档 |
| Pages 站点 | 不可搜 | 文档 |
| 完全匹配 | 整个搜索不支持 exact match | 文档 |

## 17. 文档 vs 实测（冲突 + 补充，优先级最高）

| 文档说法 | 实测 | 怎么办 |
|---|---|---|
| code 搜索可用 `extension:` / `filename:`（旧版语法列表里有） | 网页版 code 搜索里**静默失效**，1 file → 0 files | 一律改 `path:*.go` / `path:**/main.go` |
| 仓库能按 star 排（文档排序表里**没有** `sort:stars`，只有 UI 下拉写 stars/forks） | **`sort:stars` 实测有效**：`pdf stars:>1000` 默认序首条 `mynane/PDF`(3k)，加 `sort:stars` / `sort:stars-desc` 后首条变 `microsoft/markitdown`（同 555 results） | 文档缺的参数照样能用；仓库 star 序直接写 `sort:stars`，别去点下拉 |
| `is:internal` 是合法限定符 | github.com 上 `test is:internal` → **0 results**（文档也写仅 ghes/ghec） | 公网搜内部仓库这个想法不成立；私有环境里用 |
| `environment:local` / `environment:github` | github.com 上 → **0 results** | 只在 GHES 统一搜索里用 |
| `type=marketplace` | 页面在，结果区 `Unable to load page`，无 results-list | 直接开 `github.com/marketplace?query=` |
| 官方链接里出现 `type=user`（单数） | **静默回落 repositories**，659k 条，标题照样是 "Repository search results" | 用 `type=users`；永远用 `h2.sr-only` 的计数 + 标题双确认 |
| 官方链接里 `type=pullrequests` / `type=registrypackages` | 都可用：4.1M 条 "Pull request search results" / 5.5k 条 "Package search results" | 记进 §目录 |
| gist 搜索在 `gist.github.com/search` | 可用，534,349 条；计数在 `h3`（`N gist results`），无 `h2.sr-only` | 抓 gist 用 `h3` 取数 |
| 裸词搜仓库 | 只搜 name + description + topics，**不搜 README**（`pdf` 659k vs `in:readme` 5.8M） | 想扩大召回显式 `in:readme` |
| fork 是否出现在结果里 | 默认**排除**（`pdf` 659k → `fork:true` 1.3M → `fork:only` 609k） | 需要历史分支/老项目时加 `fork:true` |
| 默认排序 | **相关度**，不是 star（默认序 38.8k → 98.1k → 54.2k；`sort:stars` 后 200k → 157k → 120k） | 别把相关度序当热度序读 |

## 18. 来源清单（21 页全量）

- https://docs.github.com/zh/search-github/getting-started-with-searching-on-github/about-searching-on-github
- https://docs.github.com/zh/search-github/getting-started-with-searching-on-github/understanding-the-search-syntax
- https://docs.github.com/zh/search-github/getting-started-with-searching-on-github/sorting-search-results
- https://docs.github.com/zh/search-github/getting-started-with-searching-on-github/troubleshooting-search-queries
- https://docs.github.com/zh/search-github/getting-started-with-searching-on-github/enabling-repository-search-across-environments
- https://docs.github.com/zh/search-github/github-code-search/about-github-code-search
- https://docs.github.com/zh/search-github/github-code-search/understanding-github-code-search-syntax
- https://docs.github.com/zh/search-github/github-code-search/using-github-code-search
- https://docs.github.com/zh/search-github/searching-on-github/searching-for-repositories
- https://docs.github.com/zh/search-github/searching-on-github/searching-issues-and-pull-requests
- https://docs.github.com/zh/search-github/searching-on-github/searching-discussions
- https://docs.github.com/zh/search-github/searching-on-github/searching-code
- https://docs.github.com/zh/search-github/searching-on-github/searching-commits
- https://docs.github.com/zh/search-github/searching-on-github/searching-users
- https://docs.github.com/zh/search-github/searching-on-github/searching-for-packages
- https://docs.github.com/zh/search-github/searching-on-github/searching-wikis
- https://docs.github.com/zh/search-github/searching-on-github/searching-topics
- https://docs.github.com/zh/search-github/searching-on-github/searching-gists
- https://docs.github.com/zh/search-github/searching-on-github/searching-github-marketplace
- https://docs.github.com/zh/search-github/searching-on-github/searching-in-forks
- https://docs.github.com/zh/search-github/searching-on-github/finding-files-on-github

原始 markdown（中文页有截断时以这里为准）：`https://raw.githubusercontent.com/github/docs/main/content/search-github/<分类>/<页面>.md`
