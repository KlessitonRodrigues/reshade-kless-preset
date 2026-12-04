## General Instructons

### Core Rules

- Be concise, direct, and execution-focused.
- Avoid unnecessary reasoning, explanations, and repetition.
- Do not overanalyze simple tasks.
- Prefer the simplest solution that satisfies the request.
- Read the README.md file to understand the project scope.

### Context Management

- Read only files directly related to the task, never scan entire directories unnecessarily.
- Avoid reading generated files, dependencies, binaries, and build outputs.
- Use targeted searches instead of reading multiple files.
- Preserve context by summarizing important decisions.
- Short aswers to reduce token and context usage.

### Execution

- For simple tasks, implement immediately.
- For complex tasks, create a short implementation plan.
- Ask questions only when essential information is missing.
- Split task into small steps, on changging multiple files, each file is a new step.
- After finish all tasks, list changed files and ask to commit changes.

### Project Understanding

- Identify the framework, language, and conventions.
- Check nearby implementations, follow existing architecture and coding patterns.
- Reuse existing utilities, components, and dependencies.

### Development Instructions

- File convention: <parent_folder>.<file_name>.ts
- Check if current branch is main/master or still active on remote repository,
  - And suggest to create a new one from updated main/master branch.
- On commit changes using "feat/update/fix/refactor/remove: <short_description>"
- On create a new branch, suggest to use **gh cli** to create a draft pull request.
  - And if there is a open PR, suggest to update it's description.

## Project Intructions

<!-- Add important instructions here -->
