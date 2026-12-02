# Rust workspace hygiene: check / lint / fmt / machete / test. The `prepare`
# chain every commit must pass lives in the root justfile.

lint: lint-fmt lint-clippy machete

lint-clippy:
    @echo "Running clippy..."
    cargo clippy --no-deps --all-targets --workspace -- -D warnings

# Nightly: rustfmt.toml uses options that are unstable on the stable channel.
lint-fmt:
    @echo "Checking code format..."
    cargo +nightly fmt --all -- --check

machete:
    @echo "Running machete..."
    cargo machete

fmt:
    @echo "Formatting code..."
    cargo +nightly fmt --all

check:
    @echo "Running cargo check..."
    cargo check --all-targets --workspace

test:
    @echo "Running cargo test"
    cargo test --workspace

clean:
    @echo "Running cargo clean"
    cargo clean
