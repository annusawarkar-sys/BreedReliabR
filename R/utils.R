.br_stop <- function(..., call. = FALSE) stop(..., call. = call.)

.br_real_numeric <- function(x) is.numeric(x) && !is.complex(x)

.br_scalar_integer <- function(x, name, min = 1L, max = .Machine$integer.max) {
  if (!.br_real_numeric(x) || length(x) != 1L || is.na(x) ||
      !is.finite(x) || x != floor(x)) {
    .br_stop(sprintf("`%s` must be a single whole number.", name))
  }
  upper <- base::min(max, .Machine$integer.max)
  if (x < min || x > upper) {
    .br_stop(sprintf("`%s` must be between %s and %s.", name, min, upper))
  }
  as.integer(x)
}

.br_integer_vector <- function(x, name, min = 1L) {
  if (!.br_real_numeric(x) || !length(x) || anyNA(x) || any(!is.finite(x)) ||
      any(x != floor(x)) || any(x < min) || any(x > .Machine$integer.max)) {
    .br_stop(sprintf("`%s` must contain representable whole numbers greater than or equal to %s.", name, min))
  }
  as.integer(x)
}

.br_tolerance <- function(tol, name = "tol") {
  if (!.br_real_numeric(tol) || length(tol) != 1L || is.na(tol) ||
      !is.finite(tol) || tol < 0) {
    .br_stop(sprintf("`%s` must be a finite non-negative scalar.", name))
  }
  as.numeric(tol)
}

.br_assert_prediction <- function(x) {
  if (!inherits(x, "br_prediction")) .br_stop("`prediction` must be a br_prediction object.")
}

.br_assert_tpe <- function(x) {
  if (!inherits(x, "br_tpe")) .br_stop("`tpe` must be a br_tpe object.")
}

.br_vec_candidate_major <- function(mat) as.numeric(t(mat))

.br_candidate_block <- function(i, p) ((i - 1L) * p + 1L):(i * p)

.br_check_compatibility <- function(prediction, tpe) {
  .br_assert_prediction(prediction)
  .br_assert_tpe(tpe)
  if (!identical(prediction$basis_names, colnames(tpe$basis))) {
    .br_stop("Environmental basis columns in `tpe` must exactly match `prediction$basis_names` in name and order.")
  }
  invisible(TRUE)
}

.br_topk <- function(x, k, ids) {
  # Candidate ID is the deterministic tie-breaker.
  order(-x, ids)[seq_len(k)]
}

# Compare dimensionless discrepancies, including for covariance below one.
.br_asymmetry <- function(P) {
  size <- max(abs(P))
  if (size == 0) return(0)
  if (size > .Machine$double.xmax / 2) {
    X <- P / size
    return(max(abs(X - t(X))))
  }
  max(abs(P - t(P))) / size
}

.br_symmetric <- function(P) {
  if (max(abs(P)) > .Machine$double.xmax / 2) {
    return(P / 2 + t(P) / 2)
  }
  (P + t(P)) / 2
}

.br_spectrum <- function(P, vectors = FALSE) {
  # Keep the usual LAPACK path and seeded draws at ordinary scales.
  # At extreme scales factor a rescaled matrix and restore units on roots.
  size <- max(abs(P))
  unit <- if (size > 0 && (size < 1e-100 || size > 1e100)) size else 1
  x <- if (unit == 1) P else P / unit
  ee <- eigen(x, symmetric = TRUE, only.values = !vectors)
  ee$unit <- unit
  ee
}

.br_negative_fraction <- function(values) {
  radius <- max(abs(values))
  if (radius == 0) return(0)
  max(0, -min(values)) / radius
}

.br_rmvnorm <- function(n, mean, sigma, tol = 1e-10) {
  d <- length(mean)
  if (!all(dim(sigma) == c(d, d))) .br_stop("Internal covariance dimension mismatch.")
  # Zero is a structural case. Changing units must not turn off sampling.
  if (!any(sigma != 0)) {
    return(matrix(rep(mean, each = n), nrow = n, byrow = FALSE))
  }
  if (.br_asymmetry(sigma) > tol) {
    .br_stop("Prediction covariance must be symmetric within tolerance.")
  }
  ee <- .br_spectrum(.br_symmetric(sigma), vectors = TRUE)
  if (.br_negative_fraction(ee$values) > tol) {
    .br_stop("Prediction covariance is not positive semidefinite within tolerance.")
  }
  roots <- sqrt(pmax(ee$values, 0)) * sqrt(ee$unit)
  A <- ee$vectors %*% diag(roots, nrow = d)
  Z <- matrix(stats::rnorm(n * d), nrow = n, ncol = d)
  sweep(Z %*% t(A), 2L, mean, `+`)
}

.br_sample_env_mean <- function(tpe, H, nsim) {
  m <- nrow(tpe$basis)
  p <- ncol(tpe$basis)
  idx <- matrix(
    sample.int(m, size = nsim * H, replace = TRUE, prob = tpe$weights),
    nrow = nsim,
    ncol = H
  )
  out <- matrix(0, nrow = nsim, ncol = p)
  for (j in seq_len(p)) {
    vals <- tpe$basis[, j]
    out[, j] <- rowMeans(matrix(vals[idx], nrow = nsim, ncol = H))
  }
  colnames(out) <- colnames(tpe$basis)
  out
}
