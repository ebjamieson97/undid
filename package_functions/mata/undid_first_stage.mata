/*------------------------------------*/
/*undid_first_stage.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// What every silo estimates from its own data.
//
// With covariates, the slopes are estimated from outcomes and covariates in deviations from their
// period means (the Frisch-Waugh-Lovell theorem). There are two implementations:
//   region    one set of slopes for all periods. The silo's estimates are its time effects
//             lambda_{r,t}, the covariate-adjusted mean outcome of every period (Karim, Webb,
//             Austin & Strumpf 2026, eq. 40).
//   blended   one set of slopes for every pair of periods that is compared. The silo's estimates are
//             the differences between these pairs.

version 16
mata:

struct und_silo_data {
    real colvector n              // number of observations of every period
    real colvector y_mean         // mean of the outcome in every period
    real matrix x_mean            // means of the covariates in every period
    real colvector y_dev          // the outcome in deviations from the period means, sorted by period
    real matrix x_dev             // the same for the covariates
    real matrix places            // the first and last observation of every period
}

struct und_silo_data scalar und_demean(real colvector y, real matrix x, real colvector period, real scalar n_periods)
{
    struct und_silo_data scalar data
    real matrix values, info, means, deviations
    real colvector o, observed, constant, rows_here
    real scalar i, j
    o = order((period, (1::rows(period))), (1, 2))
    values = (y, x)[o, .]
    info = panelsetup(period[o], 1)
    observed = period[o][info[., 1]]

    data.n = J(n_periods, 1, 0)
    data.n[observed] = info[., 2] - info[., 1] :+ 1
    data.places = J(n_periods, 2, .)
    data.places[observed, .] = info
    means = J(n_periods, cols(values), .)
    means[observed, .] = panelsum(values, info) :/ data.n[observed]
    deviations = values - means[period[o], .]

    // A variable that is constant within a period has deviations of exactly zero. Rounding could
    // otherwise leave noise that passes for variation.
    for (i = 1; i <= rows(info); i++) {
        rows_here = info[i, 1]::info[i, 2]
        constant = colsum(values[rows_here, .] :!= values[info[i, 1], .])' :== 0
        for (j = 1; j <= rows(constant); j++) if (constant[j]) deviations[rows_here, j] = J(rows(rows_here), 1, 0)
    }
    data.y_mean = means[., 1]
    data.y_dev = deviations[., 1]
    data.x_mean = (cols(values) > 1 ? means[|1, 2 \ ., .|] : J(n_periods, 0, .))
    data.x_dev = (cols(values) > 1 ? deviations[|1, 2 \ ., .|] : J(rows(values), 0, .))
    return(data)
}

struct und_basis {
    real rowvector kept           // the covariates that are used
    real rowvector collinear      // the covariates that are dropped as collinear
    real matrix q, r              // the used covariates are q * r, with orthonormal columns in q
}

struct und_basis scalar und_orthogonalize(real matrix x)
{
    // Decide which covariates to keep, going through the columns of x in order, and orthogonalize
    // these. A column is dropped as collinear if the columns kept before it explain all of it but a
    // share of 1e-7 of its norm. A column of zeros (a covariate that does not vary within periods)
    // is dropped as well, but is not reported as collinear.
    struct und_basis scalar basis
    real colvector column, b, coefficients
    real scalar j, k, pass, norm, remainder
    basis.kept = basis.collinear = J(1, 0, .)
    basis.q = J(rows(x), 0, .)
    basis.r = J(0, 0, .)
    for (j = 1; j <= cols(x); j++) {
        column = x[., j]
        norm = sqrt(quadcross(column, column))
        if (norm == 0) continue
        k = cols(basis.kept)
        coefficients = J(k, 1, 0)
        // Twice, which keeps nearly collinear columns accurate
        for (pass = 1; pass <= 2 & k > 0; pass++) {
            b = quadcross(basis.q, column)
            column = column - basis.q * b
            coefficients = coefficients + b
        }
        remainder = sqrt(quadcross(column, column))
        if (remainder > 1e-7 * norm) {
            basis.kept = basis.kept, j
            basis.q = basis.q, column :/ remainder
            basis.r = (basis.r, coefficients) \ (J(1, k, 0), remainder)
        }
        else basis.collinear = basis.collinear, j
    }
    return(basis)
}

real colvector und_back_solve(real matrix r, real colvector b, real scalar transposed)
{
    // The solution z of r * z = b, or of r' * z = b, for an upper triangular r. Mata's solveupper()
    // can take a covariate on a much smaller scale than the others for collinear.
    real colvector z
    real scalar i, k
    z = b
    k = rows(b)
    if (transposed) {
        for (i = 1; i <= k; i++) {
            if (i > 1) z[i] = z[i] - quadcross(r[|1, i \ i - 1, i|], z[|1 \ i - 1|])
            z[i] = z[i] / r[i, i]
        }
        return(z)
    }
    for (i = k; i >= 1; i--) {
        if (i < k) z[i] = z[i] - r[|i, i + 1 \ i, k|] * z[|i + 1 \ k|]
        z[i] = z[i] / r[i, i]
    }
    return(z)
}

struct und_estimate {
    real colvector value          // the difference, or the time effects of all periods
    real scalar variance          // HC1 variance of the difference
    real rowvector collinear      // the covariates that were dropped as collinear
}

struct und_estimate scalar und_time_effects(struct und_silo_data scalar data)
{
    // Time effects lambda_t of the silo (region): the coefficients on the period indicators in a
    // regression of the outcome on them and the covariates
    struct und_estimate scalar estimate
    struct und_basis scalar basis
    basis = und_orthogonalize(data.x_dev)
    estimate.value = data.y_mean
    if (cols(basis.kept)) {
        estimate.value = estimate.value - data.x_mean[., basis.kept] * und_back_solve(basis.r, quadcross(basis.q, data.y_dev), 0)
    }
    estimate.collinear = basis.collinear
    return(estimate)
}

struct und_estimate scalar und_two_periods(struct und_silo_data scalar data, real scalar pre, real scalar post, real scalar use_x)
{
    // The difference in the mean outcome between the periods numbered pre and post, adjusted for
    // the covariates if use_x (blended). It is the coefficient on an indicator for post in a
    // regression with an intercept and the covariates on the observations of the two periods.
    struct und_estimate scalar estimate
    struct und_basis scalar basis
    real colvector used, a, resid, b, q_y
    real scalar n, k
    used = (data.places[pre, 1]::data.places[pre, 2]) \ (data.places[post, 1]::data.places[post, 2])
    n = rows(used)

    // The difference is a sum of a_i y_i over the observations i, which gives its variance
    a = J(data.n[pre], 1, -1 / data.n[pre]) \ J(data.n[post], 1, 1 / data.n[post])
    estimate.value = data.y_mean[post] - data.y_mean[pre]
    estimate.collinear = J(1, 0, .)
    resid = data.y_dev[used]
    k = 2
    if (use_x) {
        basis = und_orthogonalize(data.x_dev[used, .])
        estimate.collinear = basis.collinear
        if (cols(basis.kept)) {
            b = und_back_solve(basis.r, (data.x_mean[post, basis.kept] - data.x_mean[pre, basis.kept])', 1)
            q_y = quadcross(basis.q, resid)
            a = a - basis.q * b
            estimate.value = estimate.value - quadcross(b, q_y)
            resid = resid - basis.q * q_y
            k = k + cols(basis.kept)
        }
    }
    estimate.variance = (n > k ? quadsum(a:^2 :* resid:^2) * n / (n - k) : .)
    return(estimate)
}

void und_warn_collinear(string rowvector covariates, string matrix places, string scalar implementation)
{
    // One warning naming the covariates that were dropped as collinear. The rows of places are the
    // number of a covariate and where it was dropped.
    string colvector here, texts
    string scalar text
    real scalar j
    if (rows(places) == 0) return
    texts = J(0, 1, "")
    for (j = 1; j <= cols(covariates); j++) {
        here = select(places[., 2], places[., 1] :== strofreal(j))
        if (rows(here) == 0) continue
        text = covariates[j]
        if (here[1] != "") {
            text = text + " (" + und_join(here[|1 \ min((3, rows(here)))|]) +
                   (rows(here) > 3 ? " and " + strofreal(rows(here) - 3) + " more" : "") + ")"
        }
        texts = texts \ text
    }
    und_warn("Collinear covariates were dropped for implementation(" + implementation + "): " + und_join(texts, "; ") +
             ". Which of them is dropped depends on the order in which the covariates are listed, and the estimates can depend on that choice.")
}

end
