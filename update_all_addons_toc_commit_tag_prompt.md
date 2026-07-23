# Agent Prompt: Update All Addon TOC Files, Commit, Push, and Tag

Use the `update-toc-interface` skill from:

```text
C:\Users\User\.codex\skills\update-toc-interface\SKILL.md
```

You are working in:

```text
D:\Shared\Jeremy\Codex Projects\WhatevrAddons
```

Inputs I will provide:

```text
Interface versions: <versions>
Commit message: <message>
Tag name: <tag>
Tag message: <tag message>
```

Task:

1. Find every addon project folder directly under `D:\Shared\Jeremy\Codex Projects\WhatevrAddons`.
   - Include folders that contain both a `.git` directory and at least one `.toc` file.
   - Skip folders whose names start with `zzzz` unless I explicitly say to include them.
   - If a folder has no `.toc` file, skip it and report that it was skipped.

2. For each included addon project:
   - Use the `update-toc-interface` skill.
   - Update the addon `.toc` file by replacing only the line that starts with `## Interface:`.
   - Set it exactly to:

```text
## Interface: <versions>
```

   - Preserve every other line exactly.
   - Re-read the `.toc` file and confirm the final `## Interface:` value.

3. After changing files in a project folder, run that project's sync script if it exists:

```powershell
& 'C:\Program Files\Git\bin\bash.exe' scripts/sync_to_wow.sh
```

   - Run the command from that project folder.
   - If the sync script is missing, report that and continue.
   - If sync fails for any project, stop before committing that project and report the failure.

4. For each project with a successful TOC update and sync:
   - Review `git status --short`.
   - Stage only the intended `.toc` change and any intentional project instruction changes related to this task.
   - Do not stage unrelated texture, generated, local, or user changes.
   - Commit with:

```text
<message>
```

   - Create an annotated tag:

```text
<tag>
```

   - Use this tag message:

```text
<tag message>
```

   - Push the current branch.
   - Push the tag.

5. Final report:
   - List every project updated.
   - List the exact `.toc` file changed in each project.
   - List each commit SHA.
   - List each tag pushed.
   - List skipped projects and why.
   - List any projects that were not committed or pushed because of errors.

Important guardrails:

- Do not invent interface versions.
- Do not sort, deduplicate, pad, or normalize the versions.
- Do not modify `## Title:`, `## Version:`, `## X-*`, dependencies, or file lists unless I explicitly ask.
- Do not use `git reset --hard`, `git checkout --`, or destructive cleanup commands.
- Do not commit unrelated existing changes.

Example request to give this agent:

```text
Interface versions: 120007, 120005
Commit message: Update TOC interface for 11.2.7
Tag name: toc-120007
Tag message: Update TOC interface metadata for 120007
```
