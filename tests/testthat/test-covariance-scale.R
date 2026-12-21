scale_fixture <- function(a, P = diag(2)) {
  mu <- matrix(a * c(.2, 0), 2, dimnames = list(NULL, "b"))
  br_prediction(c("A", "B"), mu, a^2 * P)
}

test_that("M1 and M3 retain uncertainty below the old absolute cutoff", {
  tp <- br_tpe(cbind(b = 1))
  target <- pnorm(.2 / sqrt(2))
  for (m in c("M1", "M3")) {
    for (a in c(1, 1e-6, 1e-12, 1e-100, 1e100)) {
      x <- br_advance(scale_fixture(a), tp, k = 1, nsim = 10000,
                      method = m, seed = 413)
      expect_lt(abs(x$candidates$p_advance[1] - target), .025)
      expect_gt(x$candidates$mcse[1], 0)
      expect_equal(x$probability_sum, 1)
    }
  }
})

test_that("zero covariance preserves deterministic limits and environmental draws", {
  pr <- scale_fixture(1e-9, matrix(0, 2, 2))
  tp <- br_tpe(cbind(b = c(-1, 2)))
  x <- br_compare(pr, tp, H = 1, k = 1, nsim = 500, seed = 5)
  a <- split(x$candidates$p_advance, x$candidates$method)
  expect_identical(a$M0, a$M1)
  expect_identical(a$M2, a$M3)
  expect_true(all(a$M3 > 0 & a$M3 < 1))
})

test_that("relative PSD and symmetry checks agree across units", {
  tp <- br_tpe(cbind(b = 1))
  for (s in c(1e-24, 1, 1e18)) {
    mu <- matrix(0, 2, dimnames = list(NULL, "b"))
    ids <- c("A", "B")
    bad <- s * matrix(c(1, 2, 2, 1), 2)
    asym <- s * matrix(c(1, .1, 0, 1), 2)
    expect_error(br_prediction(ids, mu, bad), "positive semidefinite")
    expect_error(br_prediction(ids, mu, asym), "symmetric")
    expect_identical(br_check_inputs(ids, mu, bad)$status, "FAIL")
    expect_identical(br_check_inputs(ids, mu, asym)$status, "FAIL")
    # Between constructor and sampling margins.
    edge <- s * diag(c(1, -1e-9))
    audit <- br_check_inputs(ids, mu, edge)
    expect_true(any(audit$checks$item == "Downstream numerical margin" &
                    audit$checks$status == "WARNING"))
    near <- br_prediction(ids, mu, edge)
    expect_error(br_advance(near, tp, k = 1, nsim = 10, method = "M1"),
                 "positive semidefinite")
    for (small in c(0, -1e-14, 1e-14)) {
      pr <- br_prediction(ids, mu, s * diag(c(1, small)))
      fit <- br_advance(pr, tp, k = 1, nsim = 1000, method = "M1", seed = 7)
      expect_lt(abs(fit$candidates$p_advance[1] - .5), .08)
    }
  }
})

test_that("Omega retains tiny positive variances and uses exact zero conventions", {
  tp <- br_tpe(cbind(b = c(0, 2)))
  for (a in c(1, 1e-6, 1e-12, 1e-100, 1e100)) {
    d <- br_omega(scale_fixture(a), tp, H = 2)$candidate
    expect_equal(d$pred_var / a^2, c(1, 1))
    expect_equal(d$omega, c(.52, .5))
    z <- br_omega(scale_fixture(a, matrix(0, 2, 2)), tp, H = 2)$candidate
    expect_identical(z$omega, c(Inf, 0))
  }
})

test_that("rank-deficient and correlated inputs remain stochastic under a unit change", {
  tp <- br_tpe(cbind(b = 1))
  for (rho in c(-1, -.5, .5, 1 - 1e-12)) {
    P <- matrix(c(1, rho, rho, 1), 2)
    exact <- pnorm(.2 / sqrt(2 - 2 * rho))
    for (a in c(1e-9, 1e4)) {
      pr <- scale_fixture(a, P)
      fit <- br_curve(pr, tp, H = 1, k = 1, nsim = 4000, seed = 222)
      z <- fit$candidates
      keep <- z$method %in% c("M1", "M3") & z$candidate == "A"
      expect_true(all(abs(z$p_advance[keep] - exact) < .04))
    }
  }
})
