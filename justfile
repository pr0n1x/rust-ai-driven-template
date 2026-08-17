# Recipes live in just/*.just, one file per concern; this root file keeps
# the aliases, the imports, and the variables no one concern owns.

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
import 'just/compose.just'
import 'just/dns.just'
import 'just/cert.just'
