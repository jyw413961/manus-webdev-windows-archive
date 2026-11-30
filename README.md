# Manus WebDev · Windows 插件归档

本仓库收录 Manus Studio `2.1.9.0` 随附的 `manus-webdev` `0.0.88`（`windows-amd64`）。原始文件保留在 `addon.json` 和 `runtime/`，可直接查阅 Agent 操作说明、MCP 工具定义、项目模板和运行时实现。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| [`addon.json`](addon.json) | 插件清单。声明版本、MCP 入口、Agent 可见工具、宿主回调和 Skills。 |
| [`runtime/mcp/`](runtime/mcp/) | `server.mjs` 是打包后的 MCP 服务入口。`starters/` 包含 Web、Expo 移动端和游戏模板。 |
| [`runtime/skill/`](runtime/skill/) | WebDev 主流程、本地开发、SEO，以及构建、发布和托管服务的参考文档。 |
| [`runtime/checkpoint-preview.html`](runtime/checkpoint-preview.html) | 插件清单注册的 checkpoint 截图容器页。 |
| [`runtime/diagnostic/`](runtime/diagnostic/) | 本地语言服务（LSP）诊断入口和语言预设。 |
| [`runtime/game-dev/`](runtime/game-dev/) | 游戏模板、资源和本地构建、预览、导出脚本。 |
| [`runtime/skill-game-asset-catalog/`](runtime/skill-game-asset-catalog/) | 游戏素材目录的检索、获取和适配说明。 |
| [`runtime/node_modules/`](runtime/node_modules/) | 随 Windows 插件分发的运行时依赖。 |

## 能力和工具入口

| 能力 | 工具与行为 | 原始说明 |
| --- | --- | --- |
| 初始化或接入项目 | `webdev.init_project` 创建托管项目。空本地目录直接初始化并显示存储提示，非空目录先弹代码存储确认卡。`webdev.attach_project` 绑定已有项目。 | [本地开发](runtime/skill/worklocally/SKILL.md) · [项目配置](runtime/skill/references/project.md) |
| 开发预览 | `webdev.config` 管理 `runtime/dev-commands`。侧边栏预览连接当前开发进程的 HTTP 端口，工作区修改可在保存 checkpoint 前预览。 | [开发进程与预览](runtime/skill/references/runtime.md) |
| Manus Git 与网站版本 | 本地走 `webdev.manus_git`，云端走受管 Git。推送被接受后，平台可将 `main` 提交记录为 checkpoint，并输出版本卡。 | [Git 与 checkpoint](runtime/skill/references/git-checkpoints.md) |
| 构建与发布 | `webdev.config` 声明 `build` 或 `deploy`。`POST publish` 提交后台任务，平台基于最新已保存的 checkpoint 构建并发布静态产物、容器或两者。 | [构建规则](runtime/skill/references/build-contracts.md) · [发布流程](runtime/skill/references/git-checkpoints.md#publish-outcomes) |
| 数据库与 Redis | `webdev.config` 的 `PUT config/features` 声明 `database` 或 `redis`。Manus 提供托管实例，数据库表结构和迁移由应用负责。 | [能力开关](runtime/skill/references/features.md) · [数据库](runtime/skill/references/database.md) · [Redis](runtime/skill/references/redis.md) |
| 对象存储 | 应用通过 Manus 运行时 API 获取预签名 URL，再上传文件。已存对象可用项目内的 `/manus-storage/<key>` 地址引用。 | [对象存储](runtime/skill/references/storage.md) |
| 密钥与集成 | `webdev.request_secrets` 请求项目密钥。配置工具支持 Shopify、Stripe 等集成流程。 | [密钥](runtime/skill/references/secrets.md) · [配置接口](runtime/skill/references/configuration.md) |

桌面端插件负责本地项目接入、开发进程、Git 传输和平台请求。Checkpoint 记录、发布构建、线上托管、数据库和对象存储由 Manus 平台提供。

查完整流程，从 [WebDev 主说明](runtime/skill/SKILL.md) 开始。查工具名和调用方，先看 [插件清单](addon.json)。查入参定义，在 [MCP 服务文件](runtime/mcp/server.mjs) 中搜索工具名、`inputSchema` 或 `tools/list`。
