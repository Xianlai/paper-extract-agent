---
name: paper-deep-read
description: 深度阅读并分析一篇学术论文，通过 4-agent 验证循环 + 六维度文档质量评估产出经过验证的 HTML 分析文档。在需要彻底理解论文并产出可靠分析时使用。
version: 2.2.0
---

# Paper Deep Reader — 论文深度阅读器

系统性地阅读和分析学术论文，产出经过验证的 HTML 分析文档。核心机制：**4-agent 验证循环**，确保分析文档全面、准确、清晰——连弱模型都能读懂。

## 使用方式

```
/paper-deep-read <论文路径>
```

- **论文路径**: 论文文件的路径（HTML 或 PDF）

## Agent 架构

| Agent | 角色 | 模型 | 可读 |
|-------|------|------|------|
| **A** | 精读者 | Opus | 论文 + WebSearch |
| **B** | 出题者 | Opus | 论文 + WebSearch |
| **C** | 闭卷答题者 / 可读性提问者 | Haiku | 仅分析 HTML |
| **D** | 评估者 | Opus | 论文 + C 的答案 |

## 完整流程

```
Phase 1 ─────────────────────────────────────────────────────
  ┌─ A: 读论文 → 写分析初稿 ─┐
  ├─ C: 读初稿 → 可读性提问 → A expand (1轮) ─┤
  ├─ B: 读论文 → 出题 ───────┤  四者并行
  └─ D: 读论文 (预加载, 跨轮存活) ─┘
  等待全部完成

Loop (最多 3 次, 每次含 Phase 2 + Phase 3) ─────────────────
  Phase 2: C 读文档答题 → SendMessage 给 D(题目+C答案) → D 评估
  Phase 3: D → A 修补文档 || D → B 修改题目 (并行)
  
  终止条件 (任一满足即退出):
    - 分数达标: 客观题 ≥ 90% AND 简述题 ≥ 8/10
    - 超时: 从 Phase 1 起总用时 > 30 min

聚合 + 自动修补 ──────────────────────────────────────────
  聚合步骤: 写入训练语料
  A 自动修补: 根据 D 最后一轮 overall_weak_areas 定向修补文档

Phase 4: 汇报最终结果
```

### Phase 1: 准备 + 并行生成

**步骤 1.1 — 准备**

1. 验证论文文件存在且可读
2. 提取论文标题（从 HTML `<title>` 或 PDF 元数据）
3. 生成 slug：小写，空格和特殊字符替换为连字符
4. **WebSearch 获取 arXiv ID**：用论文标题搜索，获取 arXiv ID（如 `2603.28052`）。若搜索不到则标记为 `noarxiv`
5. 确定目录和输出路径（版本号递增逻辑同前）
6. **创建 `_traces/{version}/` 子目录**：`papers/{slug}-{arxiv_id}/_traces/{version}/`（如 `_traces/v1/`），存放本轮所有中间产物（题目、答题、评估 JSON）。版本号与分析 HTML 版本号对应，重跑不覆盖历史 traces
7. **与用户确认**后继续

**步骤 1.2 — 并行调度 (A + C 可读性 || B)**

以下四者**同时启动**，互不依赖：

| 任务 | Agent | 说明 |
|------|-------|------|
| A 写文档 | Opus | 读论文 + WebSearch，生成 HTML 分析初稿 |
| C→A 可读性 | Haiku→Opus | C 读初稿提问（最多 5 题），A expand/already_exists/skip，**1 轮** |
| B 出题 | Opus | 读论文 + WebSearch，出首轮题目 |
| D 预读 | Opus | 读论文全文到上下文，**跨轮存活**——后续每轮通过 SendMessage 接收题目和 C 的答案，无需重读论文 |

A、B、D 均仅读论文，互不依赖。C 需等 A 初稿落盘后开始，但与 B、D 并行。

⚡ D 论文阅读 (~2.5 min) 从每轮重复变为一次性，后续每轮省 ~2.5 min。

**A 和 B 的 WebSearch 范围**（与之前相同）：
- A：背景知识 + 相关工作 + 社区批评 + 计算成本
- B：论文中概念/方法的原理和背景（不向外引申，考题锚点在论文内）

**C→A 可读性（1 轮）**：C（可读性提问者模式）读 A 的初稿，提出 `clarification_questions`。A 对每个问题 expand/already_exists/skip。1 轮即止——目标是消除概念黑洞，不追求完美。详细流程见 `agent-c-prompt.md` 模式 B 和 `agent-a-prompt.md` Phase 2.5 节。

**C→A 完成后 —— 通知用户初稿可读**：

此时 A 的初稿已通过可读性检查（概念解释补全），具备良好的可读性。**立即告知用户**：

```
📄 分析初稿已生成：{输出路径}
后续验证循环还会进一步优化文档（补充、删减、改写），内容可能会有变化。
```

用户无需等到全流程结束，此时就可以开始阅读。后续 Phase 2-3 的修补 + 自动修补不会推倒重来，但会对文档做定向调整。

**Phase 1 完成条件**：A 文档落盘 + C→A 完成 + B 题目 JSON 落盘到 `_traces/{version}/questions-round1.json`。

**Phase 1 完成后**：运行 `bash scripts/progress.sh` 刷新进度面板，确认所有产出就绪。

### Phase 2: 答题 + 评估

D 已在 Phase 1 预读论文并保持存活，本阶段只需 C 答题然后传给 D。

**步骤 2.1 — Agent C（闭卷答题）：**

使用 `agent-c-prompt.md` 模式 A 调度。

- `{分析文档路径}`: 当前版本的 HTML
- `{题目}`: B 的题目（首轮为 Phase 1 产出，后续轮为 Phase 3 B 修改后的题目）

C 答题完成后，将答案 JSON 落盘到 `_traces/{version}/answers-round{N}.json`。

**C 答题完成后**：运行 `bash scripts/progress.sh` 刷新进度面板。

**步骤 2.2 — SendMessage 传给 D：**

C 答题完成后，通过 SendMessage 将以下内容传给 Phase 1 启动的 D：
- 本轮 C 的答案 JSON（含 reasoning、confidence、source）
- 本轮 B 的题目 JSON（含 answer_key 和 scoring_criteria。首轮 B 题目已就绪，后续轮为 Phase 3 产出）

D 已有论文在上下文中（Phase 1 预读），加上题目和 C 的答案即可立即评估。**D 不重读论文**。

D 评估完成后，将评估 JSON 落盘到 `_traces/{version}/evaluation-round{N}.json`。

**D 评估完成后**：运行 `bash scripts/progress.sh` 刷新进度面板，展示本轮分数和达标判定。

Agent D 返回两套反馈：
- **给 A 的反馈**：C 的答案 + reasoning + D 的评分和评分理由 + overall_weak_areas（A 据此修补文档。A **不**看 B 的 answer_key，防止对题修补）
- **给 B 的反馈**：failure_summary（客观题失败 + 简述题薄弱 + overall_weak_areas + questions_too_easy，**不含** C 答案全文——B 保持对分析文档的盲目）

### Phase 3: 并行修补 (D → A || D → B)

**步骤 3.1 — Agent A（修补文档）：**

A 接收 D 的反馈（C 的答案 + reasoning + D 的评分和理由 + overall_weak_areas），对照论文原文，修补 HTML 中 C 答不上来或答错的部分。A 不重写全文，只做定向修补（补缺失事实、澄清模糊表述、加具体数据）。修补后的 HTML 覆盖原文件。

**步骤 3.2 — Agent B（修改题目，并行）：**

B 接收 D 的 failure_summary，自适应调整题目（维度加权、难度校准、失败领域复测）。出新一轮题目 JSON。B 不读分析 HTML，不读 C 答案全文。

**Phase 3 完成条件**：A 文档落盘 + B 新题目 JSON 落盘到 `_traces/{version}/questions-round{N}.json`。

**Phase 3 完成后**：运行 `bash scripts/progress.sh` 刷新进度面板，确认修补完成并展示下一轮入口。

### 循环判定

Phase 2 + Phase 3 算 1 次完整循环。每次循环结束后判定：

- ✅ **分数达标**（客观题通过率 ≥ 90% AND 简述题平均分 ≥ 8/10）→ 退出循环，进入聚合步骤
- ⏰ **总用时 > 30 min**（从 Phase 1 启动起算）→ 退出循环，进入聚合步骤
- 🔄 **否则** → 继续下一次循环（C 读 A 修补后的文档答 B 修改后的题 → D 评估 → A/B 修补）
- 最多 3 次循环。3 次后无论如何进入聚合步骤

**每次循环结束后**：运行 `bash scripts/progress.sh` 刷新进度面板，展示累计轮次和最新分数。

### 聚合步骤：写入训练语料

循环结束后、Phase 4 之前，由 Agent D 将本轮所有 `_traces/` 数据聚合写入顶层 `data/training_corpus.json`：

1. 读取 `_traces/{version}/` 下所有轮次的题目、答题、评估 JSON
2. 读取最终分析 HTML 的六维度评分（从最后一轮评估中提取 `document_quality_scores`）
3. 组装为一条训练样本，**追加**到 `data/training_corpus.json`（不覆盖已有条目）
4. 格式见 `agent-d-prompt.md` 末尾的 `training_corpus_entry` 模板

### 自动修补薄弱领域

循环达标后、Phase 4 之前，**自动**对 D 标记的薄弱领域做最后一轮定向修补（不再考试验证）：

1. Agent A 接收 D 最后一轮评估的 `feedback_for_a.overall_weak_areas`
2. 对照论文原文，对每个薄弱领域做外科手术式修补（补缺失事实、澄清模糊表述、加具体数据）
3. 修补覆盖写入分析 HTML，新增内容用 `<span class="tag">[Phase3补充]</span>` 标记

修补完成后运行 `bash scripts/progress.sh` 刷新面板。

### Phase 4: 汇报最终结果

自动修补完成后，向用户**一次性汇报**最终结果（不询问是否接受）：

1. **验证结果**：最后一轮的客观题通过率 + 简述题均分 + 分维度得分 + 六维度文档质量评分
2. **修补清单**：A 自动修补了哪些薄弱领域
3. **社区批评摘要**：Agent A 搜索到的要点
4. **分析 HTML 文档路径**

用户如有额外深化需求可在此基础上提出，A 做进一步修补（不再考试）。

`data/training_corpus.json` 已在本轮结束时自动更新。

---

## 关键规则

- **不得修改论文文件** — 全程只读
- **Agent 隔离至关重要** — B 永远看不到分析文档，C 永远看不到论文，D 永远看不到分析文档
- **`_traces/` 隔离** — 各 Agent 只写不读自己的 `_traces/` 产物。Agent A/B/C/D 均不得读取 `_traces/` 目录下的任何文件（防止跨轮信息泄漏：B 看到 C 的历史答案 → 出题失准；C 看到 D 的历史评分 → 答题被暗示）。只有聚合步骤允许 D 读取 `_traces/`（此时所有轮次已结束）
- **C 的反作弊由 agent-c-prompt.md 中的 4 层防线强制执行**
- **追踪进度** — 每个阶段使用任务追踪
