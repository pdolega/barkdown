# Diagrams

The happy path, from a commit to users:

```mermaid
flowchart LR
  A[Commit] --> B{Tests pass?}
  B -->|yes| C[Build app]
  B -->|no| D[Fix it]
  D --> A
  C --> E([Ship])
```

And how the parts talk to each other.

```mermaid
sequenceDiagram
  participant U as User
  participant S as Shrike
  participant M as mermaid
  U->>S: Press Esc
  S->>+M: parse(source)
  alt valid
    M-->>-S: scene
    S-->>U: Drawing
  else broken
    M-->>S: line and reason
  end
  Note over U,S: Double-click to edit
```

Text goes on below it.

```mermaid
flowchart TD
  subgraph app [The app]
    A[(Database)] ==> B((Core))
    B -.-> C{{Cache}}
  end
  C --> D[/Input/]
  D --> E[[Sub]]
  E --o F>Flag]
  B --> F
  classDef hot fill:#ffdddd,stroke:#cc5555
  class B hot
```

```mermaid
flowchart LR
  A[Start --> B
```

```mermaid
stateDiagram-v2
  [*] --> Drawn
  Drawn --> Editing: double-click
  Editing --> Drawn: Esc
```

A kind that is not drawn yet:

```mermaid
gantt
  title Plan
```

- in a list

  ```mermaid
  flowchart LR
    A[Ship 🚀] --> B[日本語]
  ```
