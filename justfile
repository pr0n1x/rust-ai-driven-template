# Recipes live in just/*.just, one file per concern; this root file keeps
# the aliases, the imports, and the variables no one concern owns.
# `import` merges everything into a single namespace, so the files use
# each other's variables and recipes freely (e.g. the dns recipes drive
# compose.just's `compose` wrapper).

alias h := help
alias c := check
alias f := fmt
alias l := lint
alias t := test
alias p := prepare
alias pr := prepare
alias ctx := dc-context
alias context := dc-context
alias up := dc-up
alias down := dc-down
alias wipe := dc-wipe

help:
    @just --list

import 'just/rust.just'
import 'just/git.just'
import 'just/spec.just'
import 'just/api.just'
import 'just/compose.just'
import 'just/dns.just'
import 'just/cert.just'

# The chain every commit must pass (aliased to `just p`): it spans rust.just,
# spec.just and api.just, so it lives here beside the imports.
prepare: check lint test spec-check api-lint
