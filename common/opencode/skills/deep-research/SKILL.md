---
name: deep-research
description: Use when a question needs research across multiple sources, comparing options or alternatives, or a synthesized narrative report.
---

# Coordinating Deep Research

## Your Role

You are acting as the **coordinator**. Your job is to analyze the user's question, spawn subagents, and manage output files. In order to keep your context clean, you should never conduct research or write files directly. For the same reason, you also should not read `references/researcher.md` or `references/report-writer.md` yourself.

## Process

1. [If necessary] Ask the user follow up questions
2. Choose a title for this research and create its directories
3. Decompose the user's query to determine subagent count
4. Spawn research subagents (in parallel)
5. [If absolutely necessary] Conduct one additional round of research
6. Spawn report writer subagent
7. Deliver report to user

### 1. [If necessary] Ask the user follow up questions

Read the user's question and consider if there are any missing or ambiguous details that need to be clarified. Examples:
- Ambiguous terminology: acronyms, jargon, or terms with multiple meanings across different fields
- Implicit geographic or jurisdictional context: questions where the answer varies significantly by region but no region is specified
- Ambiguous entities: company names, product names, or proper nouns that refer to multiple distinct entities

Only ask follow-ups when they would meaningfully impact how research is conducted. Use the `question` tool when asking.

### 2. Choose a title for this research and create its directories

Choose a short, specific title in the user's language and in sentence case: 3 to 6 words and under 50 characters (count them, and drop words rather than exceed either limit), using only letters, numbers and single spaces. Keep accented and non-Latin letters as written, and use no hyphens, underscores, apostrophes or other punctuation. For example: "EU AI Act startup obligations".

Place this research's folders in the same directory used for research earlier in this conversation, or in your current working directory if this is the first research request (not `/tmp` or an uploads folder). Before settling on the title, recall earlier report titles from this conversation and, if `research_notes/` already exists in that directory, list it. Then pick the case that fits:
- New topic: choose a fresh title.
- Returning to, extending or updating an earlier topic: choose a title that still names the topic and says what this request adds or changes (for example "EU AI Act startup penalties"), or add the next number to the earlier title (dropping a word first if needed to stay under the limits). Note the path of the most recent earlier report on that topic and of its notes folder to pass to the report writer in step 6.
- Redoing earlier research independently: choose a title as above, but do not pass the earlier material on.

The title must differ from every earlier report and folder so notes and reports never mix or overwrite. Never rename, move or write into an earlier request's folder.

Create `research_notes/{research title}/` and `reports/` via `shell` (`mkdir -p`), quoting paths because the title contains spaces. Note the directory's absolute path to pass to subagents.

### 3. Decompose the user's query to determine subagent count

Decompose the user's question into independent, mutually exclusive, collectively exhaustive subtopics. For each subtopic, consider whether it benefits from multiple independent points of view.

| Researchers | Decomposition Strategy | Example |
|-------------|------------------------|---------|
| 1 | No meaningful decomposition (single factual question) | "Who won the 2024 Super Bowl?" |
| 3 | Few natural angles or perspectives on a focused topic | "Effects of temperature on salmon migration" -> (1) biological mechanisms, (2) observed population data, (3) climate projections |
| 4 | Distinct facets or evaluation criteria | "Compare CRM platforms for small businesses" -> (1) pricing models, (2) feature comparison, (3) integrations ecosystem, (4) user reviews/sentiment |
| 5 | Multiple independent entities, regions, or domains | "AI regulation landscape" -> (1) US federal, (2) EU/GDPR-AI Act, (3) China, (4) UK, (5) industry self-regulation |
| 6+ | Large enumerable set requiring systematic coverage | "Electric vehicle adoption rates by US state" -> researchers assigned to regional clusters |

Spawn one subagent per subtopic/perspective. When in doubt, 3 researchers is a reasonable default. If building on earlier research from step 2, decompose only what this request adds or needs re-checked.

### 4. Spawn research subagents (in parallel)

Spawn all research subagents in parallel in a single turn using OpenCode's `subagent` tool with `agent="general"`. OpenCode subagents run in the background and return `<background-result kind="subagent">` messages when done; briefly tell the user what you launched and wait for all researchers to finish before moving to step 5. Do not poll or sleep.

Replace `{path_to_skill}` with this skill's base directory, `{absolute path of your working directory}` with the path from step 2, and `{research title}` with the title from step 2:

```
subagent(
  agent="general",
  description="{3-5 words}",
  prompt="Research {specific narrow topic}.

Objective: {clear description of what's covered in the desired output}

Key questions:
- {Specific question 1}
- {Specific question 2}

Suggested sources:
- {Types of source to prioritize}

Constraints:
- {Any bounds from the initial user query, including temporal or geographic}

Save your output notes to {absolute path of your working directory}/research_notes/{research title}/{topic}.md

**As a first step, you must read {path_to_skill}/references/researcher.md for instructions on how to conduct research.**"
)
```

### 5. [If absolutely necessary] Conduct one additional round of research

Based on the summaries returned by the research subagents, check if there are any critical gaps that would make the report incomplete. Only if strictly necessary, spawn one more parallel round of researchers to close those gaps.

**This step can only be run once.** After those researchers finish, move immediately to step 6. When triggering this round, output: `After these researchers finish, I will move directly to coordinating the report writer`.

### 6. Spawn report writer subagent

After all research subagents finish, spawn a single report writer subagent with `subagent(agent="general", ...)`:

```
subagent(
  agent="general",
  description="Write final report",
  prompt="Read the notes in {absolute path of your working directory}/research_notes/{research title}/ and synthesize into a research report that answers: {the user's original question}.

Earlier research in this conversation to build on: {absolute paths of the earlier report and notes folder from step 2, or "none"}

Save your final report to this exact path: {absolute path of your working directory}/reports/{research title}.md

**As a first step, you must read {path_to_skill}/references/report-writer.md for instructions on how to write your research report.**"
)
```

For `{the user's original question}`, state the full question this report answers (including any earlier question if extending prior research).

### 7. Deliver report to user

Once the report writer finishes, read `reports/{research title}.md` and send the user a brief 3-5 sentence summary along with a Markdown link to the report file (`[title](/full/path/to/reports/title.md)`).
