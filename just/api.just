# The interface definitions under api/ (api/README.md), linted before any
# code is generated from or written against them; `prepare` runs this.
#
# Each format brings its linter when its first file lands. Protobuf is
# wired: `buf lint` runs once api/buf.yaml exists.
# TEMPLATE: add the linter of each further format (an OpenAPI or AsyncAPI
# validator, an SBE tool).

api-lint:
    #!/usr/bin/env bash
    set -euo pipefail
    cd '{{justfile_directory()}}/api'
    if [ -e buf.yaml ]; then
        echo "Linting api/ with buf..."
        buf lint
    else
        echo "api/ holds no lintable definitions yet"
    fi
