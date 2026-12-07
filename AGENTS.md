## General Instructons

### Core Rules

- Be concise, direct, and execution-focused.
- Avoid unnecessary reasoning, explanations, and repetition.
- Prefer the simplest solution that satisfies the request.
- Read the README.md file to understand the project scope.

### Context Management

- Read only files directly related to the task.
- Use targeted searches instead of reading multiple files.
- Preserve context by summarizing important decisions.
- Short aswers to reduce token and context usage.

### Execution

- For simple tasks, implement immediately.
- For complex tasks, create a short implementation plan.
- Split tasks into small steps. Each file is a new step.
- After finish all tasks, list changed files
  - ask to commit changes and update PR description.

### Project

- Identify the framework, language, and conventions.
- Check nearby implementations, follow existing architecture and coding patterns.
- Reuse existing utilities, components, and dependencies.

### Development

- File convention: <parent_folder>.<file_name>.ts
- New branchs should by default target updated main/master branch.
- Commit changes using "feat/update/fix/refactor/remove: <short_description>"
  - Avoid commits on main/master branch.
- Use **gh cli** to create/update draft pull requests.

## Project Intructions

<!-- Add important instructions here -->
