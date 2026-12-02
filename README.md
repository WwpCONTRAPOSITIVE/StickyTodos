# StickyTodos · a desktop to-do note for macOS

StickyTodos is a lightweight, local-first to-do app that sits on your Mac desktop like a sticky note. It combines a daily task list with rich text, recurring tasks, and a little forest that grows as you make progress.

Built with SwiftUI, AppKit, and SceneKit. Requires macOS 13 or later.

## Features

- Keep the note on the desktop, float it above other apps, or use it as a regular window.
- Browse tasks by date and organize them into five categories. Rename each category to match your own life without changing existing tasks.
- Write your own motivational line under the StickyTodos title.
- Add, complete, reorder, reschedule, and delete tasks. Completed tasks stay visible with a strikethrough.
- Format selected words with bold, red text, and highlighting, both when creating and when editing a task.
- Repeat tasks daily, weekly, monthly, or yearly; each date has an independent completion state.
- Grow one tree per 100 completed task occurrences. Click the tree to explore your interactive 3D forest.
- Save locally with no account or cloud service.

## Build and open

Requires Xcode Command Line Tools. Quit an older StickyTodos instance from its `…` menu first. In Terminal, change to this directory, then run:

```bash
bash build-mac.sh
open dist/StickyTodos.app
```

The generated app is `dist/StickyTodos.app`; you can move it to Applications. The build script creates an app for your Mac's processor. It does not contain your task data. If the terminal reports that `build-mac.sh` is missing, change into the extracted archive's `Source` subfolder.

## Tasks and formatting

- Browse dates with the arrows, calendar, or Today button.
- Choose a category at the bottom. Type a task and press Return or `+` for quick plain-text entry.
- To format a task while creating it, type in the bottom field and click the text-format icon next to it. In the editor, select part of the text and choose **B**, **Red**, or **Highlight**. Click **Save**.
- To format an existing task, right-click its row and choose the text-editing item, or double-click the task. Select text in the editor; use the buttons or right-click the selection for the formatting menu. `⌘B` toggles bold.
- Drag the six-dot handle to reorder tasks, or use the row's right-click menu.
- Use `⌘⇧R` while the app is active, or the `…` menu, to create a daily, weekly, monthly, or yearly recurring task. Each occurrence has its own completion state.
- Open the top-right `…` menu and choose the customization item to edit all five category names and the motivational line. You can also right-click a category heading to open the same editor. Leaving a field blank restores its default.

## Growing forest

Every 100 currently completed task occurrences grow one tree. A recurring task completed on two dates counts twice. The current tree's progress appears at the top of the note. Click it to open an interactive 3D forest; drag to rotate and use the trackpad to zoom. Undoing a completion, or deleting a completed task, updates the count and forest.

## Your data

Tasks are saved locally in `~/Library/Application Support/StickyTodos/tasks.json`. Category display names and the motivational line are stored in macOS app preferences under the same bundle ID. The app makes a byte-for-byte backup in the adjacent `Backups` folder before editing an existing task file, then uses atomic writes. Existing dates, ordering, recurring history, and partial bold text are preserved on upgrade. The old `Content` category maps to `Work`.

Do not run two versions at once. The app checks for an older running version before opening the same task file. Your personal task data is outside the app bundle and this repository.

## Tests

On a Mac, from this directory:

```bash
bash test-mac.sh
```

Tests cover loading and backups, ordering, recurring completion counts, 100-completion tree milestones, partial formatting persistence, and customization preferences.
