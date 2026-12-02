//! `wrap_err` without the anyhow-compat `context` aliases.
//!
//! `eyre::WrapErr` and `snafu::ResultExt` both add a `context` / `with_context`
//! method to `Result`, so importing both in one scope makes `.context(..)`
//! ambiguous. This is a trimmed copy of `eyre::WrapErr` that keeps only
//! `wrap_err` / `wrap_err_with` (dropping the `context` / `with_context`
//! aliases), so eyre wrapping and snafu's `context` selectors can coexist in the
//! same module. Import this [`WrapErr`] instead of `eyre::WrapErr`.

use std::fmt::Display;

use eyre::Report;

/// Wrap an error value with additional context, producing an [`eyre::Report`].
/// The same surface as [`eyre::WrapErr`] minus its `context`/`with_context`
/// aliases (see the crate docs for why).
pub trait WrapErr<T, E> {
    /// Wrap the error value with a new context message.
    fn wrap_err<D>(self, msg: D) -> Result<T, Report>
    where
        D: Display + Send + Sync + 'static;

    /// Wrap the error value with a context message evaluated lazily, only once
    /// an error actually occurs.
    fn wrap_err_with<D, F>(self, f: F) -> Result<T, Report>
    where
        D: Display + Send + Sync + 'static,
        F: FnOnce() -> D;
}

impl<T, E> WrapErr<T, E> for Result<T, E>
where
    E: std::error::Error + Send + Sync + 'static,
{
    #[track_caller]
    fn wrap_err<D>(self, msg: D) -> Result<T, Report>
    where
        D: Display + Send + Sync + 'static,
    {
        match self {
            Ok(value) => Ok(value),
            Err(error) => Err(Report::new(error).wrap_err(msg)),
        }
    }

    #[track_caller]
    fn wrap_err_with<D, F>(self, f: F) -> Result<T, Report>
    where
        D: Display + Send + Sync + 'static,
        F: FnOnce() -> D,
    {
        match self {
            Ok(value) => Ok(value),
            Err(error) => Err(Report::new(error).wrap_err(f())),
        }
    }
}
