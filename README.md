# DarkNotes (SwiftUI macOS App)

Minimal pitch-dark personal notes / tasks app powered by local AI (Ollama).

## Requirements

- macOS 13 or later
- Xcode / Xcode command-line tools
- Swift 5.9 or later
- (Optional) [Ollama](https://ollama.com) running locally on `http://127.0.0.1:11434` with a model named `llama3`

## Run

```bash
cd /Users/unknown1/Desktop/Node
swift run
```

The first launch may take a bit while SwiftPM resolves and builds the package. When it runs, a macOS window will appear with:

- Pitch-dark background and white text
- Pill-shaped input bar at the bottom with:
  - Left: animated category label (local heuristic + optional Ollama refinement)
  - Center: text field
  - Right: mic button (speech-to-text)
- Stacked cards for notes/tasks with smooth spring animation

