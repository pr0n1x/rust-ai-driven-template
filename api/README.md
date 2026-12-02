# Interface definitions

The wire formats and APIs of the project, each in its native format. The
project is spec-first: a definition here is the source of truth for what
crosses a boundary, it is reviewed before the code that speaks it, and code
is generated from it wherever the format has a generator
([agents/task-workflow.md](../agents/task-workflow.md), "Design changes").

| Kind of boundary | File |
|---|---|
| an HTTP API | `<name>.openapi.yaml` |
| a gRPC service | `<name>.proto` |
| a message stream or a binary wire | `<name>.asyncapi.yaml`, an SBE schema — whatever the boundary needs |

A change to a contract is an edit here with an entry in a decision log,
never a side effect of an implementation.

`just api-lint` lints what is here and is part of `just p`; a format's
linter is added to `just/api.just` with the first file of that format.
