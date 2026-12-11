# NinebotDashX 主题商店

在 App 的仪表主题列表里打开「主题商店」，下载并使用主题。已安装的主题保存在手机上。切回内置主题时，仍可从商店重新选择已下载的主题。更新目录后，商店会提示哪些已下载的主题有新版。

## Flux 商城

iOS Build 157 和 Android 0.4.47 可在 `dist/index.v1.json` 下载 Flux 主题。DashX 自有主题源码在 `theme-store/flux/`。Dash 上游主题保留原作者、许可和固定提交，和 DashX 主题使用同一份目录。已装的矢量版保留原安装记录，下载 Flux 版后可在主题列表切换。

验证和发布自有主题时，先用实际 Flux 解释器检查主题包。提交主题源码和素材后，通过 `python3 tools/flux_theme_packages.py --output <输出目录> --register <已推送提交>` 生成可导入的 `.ndtheme` 和固定 SHA-256 的商城目录。提交 `dist/index.v1.json` 后，App 可以刷新。每日同步上游时会保留 DashX 自有主题。

以下是旧矢量包的维护说明，适用于已随安装包附带的主题和已安装的矢量主题。

| 系统 | 编辑主题数据 | App 读取的发布目录 |
| --- | --- | --- |
| iOS | `theme-store-src/ios/` | `ios/NinebotDashX/NinebotThemes/store/v3/` |
| Android | `theme-store-src/android/` | `android/app/src/main/assets/theme-store/v3/` |

两个系统分别读取 GitHub `main` 分支下自己的 `index.json`，并从同目录的 `objects/` 下载带 SHA-256 的主题包。只更新一个平台时，在相应的源码目录操作。本地可运行 `python3 tools/theme_store.py --platform ios` 或 `python3 tools/theme_store.py --platform android` 生成预览目录。主题完成复核后，提交主题源码和生成的目录到 `main`，App 即可刷新。手动运行「Validate theme stores」可从当前分支生成并下载两个平台的候选目录。

两端各有一份 V3 商店目录。目录中的 `schema: 3` 表示索引版本，每个条目仍对应实际采用的 V1、V2 或 V3 绘制格式。同一主题 ID 采用版本最高的有效源码。新索引发布后，支持该目录的 App 可刷新、下载或更新主题包。

## Dash 热主题

iOS Build 157 和 Android 0.4.47 的 Flux 商店统一读取 `dist/index.v1.json`。标准 Dash 热主题沿用原作者的固定提交、作者、许可证、安装 ID 和文件 SHA-256。

「Sync Dash hot themes」每天北京时间 04:17 同步。也可在 Actions 手动运行，勾选 `dry_run` 只验证。工作流校验上游清单和每个文件的字节数、SHA-256 后，才发布变化的目录。

热主题中的 `snapshotClockText(s)` 在 DashX 显示车辆本次运行时长。车辆暂未提供运行时长时使用 App 本次骑行计时。用于动画的 `snapshotClockSec(s)` 保留时间基准。

工作流会把能确认用在画面时间文字上的系统时钟表达式改为 `snapshotClockText(s)`。支持仅格式化时间的 `Date().formatted(...)` 和本地 `HH:mm` 格式化器等写法。转换后的源码保留作者和许可，主题沿用原安装 ID，由商城读取 DashX 中固定提交的主题文件。带贴图的转换包根据清单的 `assetsLicense` 确认素材许可。无法确定用途或许可范围的写法会记入同步日志，有已上架版本时继续提供该版本。其他主题照常同步。

## 主题包 v1

主题包是 JSON，包含 `schema`、`id`、`title`、`subtitle`、`background` 和 `layers`。图层按声明顺序绘制，坐标为 848×480，`rect` 为 `[x,y,宽,高]`。颜色使用 `#RRGGBB`。优先把导航和读数放在原车状态栏及右上浮窗之外。主题包示例位于各平台的源码目录。

| 图层 | 可用字段 |
| --- | --- |
| `rect`、`ellipse` | 实心矩形、椭圆，可设 `opacity` |
| `arc` | 椭圆弧，`start` 以右侧为 0°，顺时针绘制 `sweep`；可设 `stroke` 和 `opacity`，可用 `key` 绑定 `speed` 或 `battery` |
| `pulse` | 扩张渐隐的椭圆轮廓，可设 `stroke`、`opacity` 和 `period`（秒） |
| `text` | 必填 `text`，可设 `size` 和 `align` |
| `value` | 必填 `key`，支持 `speed`、`speedUnit`、`power`、`duration`、`distance`、`battery`、`maxSpeed`、`averageSpeed`、`range`、`voltage`、`heading` |
| `tires`、`nos`、`navigation` | 调用 App 的胎压胎温、NOS、导航视口组件 |

每层都需要 `kind`、`rect` 和 `color`。一个主题最多 64 层，至少要有一层绑定车速的 `value`。`power` 使用 App 的 W/W% 设置，手机测速且无功率时使用纵向 G 值。轮胎读数、行驶时长和导航按 App 的数据源更新。自定义壁纸按主题 ID 保存。

首批五套主题以 NinebotDash v1.6.2 为来源。支持原绘制的客户端会对这五个已验证的主题包使用随 App 编译的原版布局与动效。原作者、源文件和改编日期记录在各主题的 `attribution`，上游许可与声明见 `theme-store-src/LICENSE` 和 `theme-store-src/NOTICE`。

## 主题包 v2

V2 源码放在各平台的 `vector/`。风切线和星轨邮局使用此格式，由 V3 商店索引下发。

v2 包以 `paths` 存储原画和速度数字，支持移动、直线、二次曲线和闭合轮廓。`background` 在未使用壁纸时绘制，`layers` 保存原画、读数和联动组件的顺序。导航换位、功率刻度、W/W% 和 G 切换随实时数据更新。胎压胎温、氮气余量与红光、壁纸和导航由宿主 App 提供。生成器限制包体、路径和指令数量，下载后客户端会校验 SHA-256 并解析这些绘制数据。

## 主题包 v3

V3 源码分别放在 `theme-store-src/ios/vector-v3/` 和 `theme-store-src/android/vector-v3/`。V3 可单独放置功率符号、数字与单位，设置上下分列的胎压胎温、NOS 发光余量条和导航区域。渐变与描边可分别配置常态、回收和氮气释放的颜色，氮气闪烁使用 App 的强度设置。

每个平台的 `v3/objects/` 保留曾在该目录发布过的 SHA 对象，供已缓存索引的客户端读取。日常编辑以 `theme-store-src` 为入口，下载目录由生成器更新。

## 本地转换与发布

在本地使用主题转换 Skill 复核布局，再用现有导出脚本和 `tools/theme_store.py` 生成目录。需要从上游检出批量检查时，可手动运行 `tools/sync_dash_theme_store.py`。该脚本识别有主题声明的 Swift 文件及相邻的布局 JSON，并生成转换报告。App 内置主题继续从应用加载。

布局文件需要 `schema: 1`、`background` 和 `layers`，由上游主题声明提供 ID、名称及署名。`value` 的 `clock` 或 `time` 会接入行驶时长，`motorPower` 或 `longitudinalG` 会接入 DashX 的 W/W% 与 GPS 纵向 G。布局可在 `anchors` 里给缺少的 `duration`、`power`、`distance`、`battery`、`tires`、`nos` 或 `navigation` 指定显示区域，格式和相应图层一致，省略 `kind` 与 `key`。转换保留其余绘制层和位置。

风切线和星轨邮局用 `tools/export_dash_vector_theme.py` 从 Dash v1.6.3 的 Swift 源文件提取原画路径和绘制参数。脚本校验上游文件指纹，源主题数据位于各平台的 `vector/`。

新上游主题也可提供 `主题名.dashx-v2.json`，或单独提供 `.ios.dashx-v2.json` 和 `.android.dashx-v2.json`。转换器读取 `schema: 2`、`paths`、`background`、`layers`、`navigation`，从主题声明补齐署名和名称。上架校验要求图层中提供车速、功率、胎压、氮气、骑行时长、里程及导航入口。

上游布局可提供 `主题名.ios.dashx-v3.json`、`主题名.android.dashx-v3.json` 或双端适用的 `主题名.dashx-v3.json`。每端优先采用本平台的布局，并选用可用的最高格式生成该主题。生成器也会把两端各自的自制主题加入索引。

报告中的 `needs_adaptation` 表示上游绘制需要新增或更新转换规则。新主题通过相应版本的转换和生成校验后，支持该版本的 App 刷新商店即可下载。
