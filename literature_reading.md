---
trigger: always_on
description: Ask whether to invoke relevant installed skills tailored to a paper's content before reading literature
---

# 文献阅读与技能协同规则

## 1. 核心流程
1. **触发条件**：每当用户要求阅读、精读、解读或导读一篇或多篇文献（含上传 PDF、本地 `.pdf`/`.docx`、Zotero 文献或 DOI/链接）时触发。
2. **先快速浏览再询问**：先快速浏览文献的核心信息（题目、研究问题、数据与方法、主要图表与所属方向），严禁凭空猜测；随后从当前已安装的 `academic-research-skills` 与 `scientific-agent-skills` 中，结合**该文献的具体内容**筛选 **2–5 个**真正有帮助的候选 skill，为每个给出**一句话推荐理由**（必须紧扣这篇文献本身，不为了凑数推荐无关 skill），并先询问用户是否需要调用（优先使用多选 `ask_question`，附「不调用额外 skill，直接常规阅读」选项）。
3. **按确认调用**：待用户确认后，再读取并执行所选 skill 的 `SKILL.md`；若用户未选择额外 skill，则直接开展常规阅读与答疑。
4. **跳过条件**：若用户已明确指定要使用的 skill、明确表示“直接读/不用调用 skill”，或只是对当前对话中已读完文献的某个具体细节追问，则直接回答，不再重复询问。

## 2. 常用技能匹配速查（以实际可用 `<skills>` 为准）
- **文献解析与管理**：`liteparse`（复杂版面/公式/坐标 PDF 解析）、`markitdown`（PDF/Office 转 Markdown）、`pyzotero`（检索或同步 Zotero）、`citation-management` / `paper-lookup`（核验引用与补全 BibTeX/DOI）、`bgpt-paper-search` / `research-lookup`（查证相关论断与延伸证据）。
- **精读、评估与综述**：`scientific-critical-thinking`（审视实验设计、偏差与混杂因素）、`peer-review` / `academic-paper-reviewer` / `scholar-evaluation`（审稿视角评估论文优缺点与局限）、`literature-review` / `deep-research`（多篇综述与主题综合）、`sr-screener`（系统综述批量筛选）、`academic-paper` / `academic-pipeline`（衔接论文写作或引用核查）。
- **方法与数据辅助**（仅当文献涉及对应方法或数据时推荐）：`geomaster` / `geopandas`（卫星遥感、栅格/矢量 GIS、空间统计）、`statsmodels` / `statistical-analysis` / `experimental-design`（回归、时间序列、统计检验与实验设计）、`uncertainty-and-units`（物理单位换算与误差传播）、`scikit-learn` / `shap`（机器学习与特征归因）、`dask` / `polars` / `zarr-python`（大规模数组/表格处理）、`exploratory-data-analysis`（复现或核查数据分布）。
- **图解与输出**（按需）：`markdown-mermaid-writing`（绘制方法流程或机理图）、`scientific-visualization` / `matplotlib` / `seaborn`（解读或复现统计图表）、`scientific-slides`（整理组会汇报）、`scientific-writing` / `venue-templates`（参考写作结构）；若推荐 `scientific-schematics` 或 `infographics`，须注明其依赖 OpenRouter API Key。

## 3. 联动提示
- 若阅读的是本地 `.pdf` 或 `.docx` 文件，仍同时遵守 `doc-preview` 预览规则（`show_citations` + `preview_document`）。
