/*------------------------------------*/
/*undid_common_adoption.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Stage three under common adoption.
//
// Every silo exports its estimated time effects lambda_{s,t} and the number of observations behind
// each of them (in its trends data). The ATT is beta in one regression of these estimates on silo
// effects, time effects and the treatment indicator D_{s,t} = 1(s is treated, t >= treatment time):
//   lambda_{s,t} = alpha_s + delta_t + beta * D_{s,t} + u_{s,t}
// (Karim, Webb, Austin & Strumpf 2026, Section 5.1, eq. 42), weighted by the number of observations
// of each silo and period (eq. 41) unless weights("none").

version 16
mata:

struct und_options {
    // The options of undid_stage_three
    string scalar agg, weights, implementation, pool, dir_path
    real scalar covariates, notyet, nperm, verbose, hc, ri_kernel_cutoff, by_policy
}

struct und_results {
    // The estimates: att, se, pval, jackknife se, jackknife p-value, RI p-value, weight
    real matrix agg               // the aggregate ATT, or the pooled ATT and that of every policy
    string colvector agg_labels
    real matrix sub               // the subaggregate ATTs
    string colvector sub_labels
    real matrix att_rt            // ATT(r,t): att, se, pval, n_t, number of controls, event time
    string matrix att_rt_labels   // silo, treatment time, and period
    real scalar nperm
}

struct und_cells {
    // The time effects, one row per silo and period
    string colvector silos        // the names of the silos
    real colvector treated        // for every silo, whether it is treated
    real colvector policy         // and the number of its policy (0 for control silos)
    real colvector silo, time     // for every row, the number of the silo and of the period
    real colvector lambda, n, w, post
    string colvector policy_names
    real colvector var            // for every silo, the variance of its difference
}

real colvector und_both_sides(struct und_cells scalar cells)
{
    // Whether each silo is observed both before and after treatment
    real matrix sums
    sums = und_sums_by((cells.post, !cells.post), cells.silo, rows(cells.silos))
    return((sums[., 1] :> 0) :& (sums[., 2] :> 0))
}

struct und_effects {
    real matrix x                 // the silo indicators without the period means, times sqrt(w)
    real matrix inverse           // the inverse of x'x
    real matrix info              // the rows of every period
    real colvector period_weight, leverage
    real scalar n_effects
}

struct und_effects scalar und_two_way_effects(struct und_cells scalar cells, real scalar n_silos)
{
    // Weighted projection on silo and time effects, for rows sorted by period. The time effects are
    // removed by taking deviations from the weighted mean of each period, which leaves a regression
    // on as many columns as there are silos.
    struct und_effects scalar effects
    real colvector scale
    effects.info = panelsetup(cells.time, 1)
    effects.period_weight = panelsum(cells.w, effects.info)
    effects.x = und_within_period(effects, cells, und_indicators(cells.silo, n_silos))
    // In units of each silo's weight, so that the rank does not depend on the sizes of the silos
    scale = sqrt(und_sums_by(cells.w, cells.silo, n_silos))
    effects.x = effects.x :/ scale'
    // A silo that is alone in all of its periods has no variation left
    effects.x = effects.x :* (quadcolsum(effects.x:^2) :> 1e-14)
    effects.inverse = invsym(quadcross(effects.x, effects.x))
    effects.n_effects = rows(effects.info) + n_silos - diag0cnt(effects.inverse)
    effects.leverage = cells.w :/ und_expand(effects.period_weight, effects.info) + rowsum((effects.x * effects.inverse) :* effects.x)
    return(effects)
}

real matrix und_expand(real matrix values, real matrix info)
{
    // Repeat the row of every panel for all of its observations
    real matrix expanded
    real scalar i
    expanded = J(info[rows(info), 2], cols(values), .)
    for (i = 1; i <= rows(info); i++) expanded[|info[i, 1], 1 \ info[i, 2], .|] = J(info[i, 2] - info[i, 1] + 1, 1, values[i, .])
    return(expanded)
}

real matrix und_within_period(struct und_effects scalar effects, struct und_cells scalar cells, real matrix v)
{
    return(sqrt(cells.w) :* (v - und_expand(panelsum(v, cells.w, effects.info) :/ effects.period_weight, effects.info)))
}

real matrix und_partial_out(struct und_effects scalar effects, struct und_cells scalar cells, real matrix v)
{
    // What the effects leave unexplained of the columns of v, times the square roots of the weights
    real matrix r
    real scalar pass
    r = und_within_period(effects, cells, v)
    // Twice, which removes the rounding error of the first time
    for (pass = 1; pass <= 2; pass++) r = r - effects.x * (effects.inverse * quadcross(effects.x, r))
    return(r)
}

struct und_cells scalar und_select_cells(struct und_cells scalar cells, real colvector keep)
{
    // The rows of these silos only, sorted by period
    struct und_cells scalar chosen
    real colvector rows_kept, number
    chosen = cells
    number = runningsum(keep) :* keep
    rows_kept = und_which(keep[cells.silo])
    rows_kept = rows_kept[order((cells.time[rows_kept], cells.silo[rows_kept]), (1, 2))]
    chosen.silos = select(cells.silos, keep)
    chosen.treated = select(cells.treated, keep)
    chosen.policy = select(cells.policy, keep)
    chosen.var = select(cells.var, keep)
    chosen.silo = number[cells.silo[rows_kept]]
    chosen.time = cells.time[rows_kept]
    chosen.lambda = cells.lambda[rows_kept]
    chosen.n = cells.n[rows_kept]
    chosen.w = cells.w[rows_kept]
    chosen.post = cells.post[rows_kept]
    return(chosen)
}

real rowvector und_common_regression(struct und_cells scalar cells, real scalar hc)
{
    // beta with its standard error and p-value
    struct und_effects scalar effects
    real colvector d, d_resid, y_resid, resid, h, omega
    real scalar ss_d, beta, n, k, se
    if (!any(cells.treated) | all(cells.treated)) return((., ., .))

    // beta after partialling out the silo and time effects. It is not identified if the effects
    // explain all of the treatment indicator.
    effects = und_two_way_effects(cells, rows(cells.silos))
    d = cells.treated[cells.silo] :* cells.post
    d_resid = und_partial_out(effects, cells, d)
    ss_d = quadcross(d_resid, d_resid)
    if (ss_d <= 1e-11 * quadsum(cells.w :* d)) return((., ., .))
    y_resid = und_partial_out(effects, cells, cells.lambda)
    beta = quadcross(d_resid, y_resid) / ss_d

    // The element of the HC sandwich that belongs to beta
    n = rows(d)
    k = effects.n_effects + 1
    if (n <= k) return((beta, ., .))
    resid = y_resid - beta :* d_resid
    h = effects.leverage + d_resid:^2 :/ ss_d
    omega = und_hc_omega(resid, h, n, k, hc)
    if (hc >= 2) omega = omega :/ (h :<= 1 - 1e-10)      // undefined for a leverage of one
    se = (hasmissing(omega) ? . : sqrt(quadsum(d_resid:^2 :* omega)) / ss_d)
    return((beta, se, und_t_pvalue(beta / se, n - k)))
}

struct und_products {
    // What every silo adds to the sums of squares and products behind beta
    real matrix parts             // one column per silo
    real scalar n_periods
    real rowvector weight, treated_obs, treated_cells
}

struct und_products scalar und_silo_products(struct und_cells scalar cells)
{
    // After taking deviations from the silo means, the regression on time effects and treatment
    // depends on such sums over the silos only, so any set of silos, and any assignment of treatment
    // to them, amounts to adding up these parts. Every silo's part is computed as if the silo were
    // treated.
    struct und_products scalar products
    real matrix z, means
    real colvector own
    real scalar s, n_silos
    n_silos = rows(cells.silos)
    products.n_periods = max(cells.time)
    z = und_indicators(cells.time, products.n_periods), cells.post, cells.lambda
    means = und_sums_by(cells.w :* z, cells.silo, n_silos) :/ und_sums_by(cells.w, cells.silo, n_silos)
    z = sqrt(cells.w) :* (z - means[cells.silo, .])
    products.parts = J(cols(z)^2, n_silos, 0)
    for (s = 1; s <= n_silos; s++) {
        own = und_which(cells.silo :== s)
        if (rows(own)) products.parts[., s] = vec(quadcross(z[own, .], z[own, .]))
    }
    products.weight = und_sums_by(cells.w :* cells.post, cells.silo, n_silos)'
    products.treated_obs = und_sums_by(cells.n :* cells.post, cells.silo, n_silos)'
    products.treated_cells = und_sums_by(cells.post, cells.silo, n_silos)'
    return(products)
}

real colvector und_betas(struct und_products scalar products, real matrix treated, real matrix control)
{
    // beta for every assignment. The matrices treated and control have one row per silo and one
    // column per assignment, and say which silos are used as such.
    real matrix used, own, m, m_own, coefs, rhs
    real colvector betas
    real rowvector minimum
    real scalar b, n, d, y, ss_d
    n = products.n_periods
    d = n + 1
    y = n + 2
    used = products.parts * (treated + control)
    own = products.parts * treated
    // Treatment is not identified if the effects explain (almost) all of it
    minimum = 1e-11 :* (products.weight * treated)
    betas = J(cols(treated), 1, .)
    for (b = 1; b <= cols(treated); b++) {
        if (!any(treated[., b]) | !any(control[., b])) continue
        m = colshape(used[., b], y)
        m_own = colshape(own[., b], y)
        // The time effects are collinear, as the silo means are taken out
        rhs = m_own[|1, d \ n, d|], m[|1, y \ n, y|]
        m = m[|1, 1 \ n, n|]
        coefs = invsym(m)
        coefs = coefs * rhs + coefs * (rhs - m * (coefs * rhs))
        ss_d = m_own[d, d] - quadcross(rhs[., 1], coefs[., 1])
        if (ss_d > minimum[b]) betas[b] = (m_own[d, y] - quadcross(rhs[., 1], coefs[., 2])) / ss_d
    }
    return(betas)
}

real matrix und_policy_betas(struct und_products scalar products, real matrix policy, real scalar n_policies, string scalar pool)
{
    // The ATT of every policy, and the pooled ATT (last column), for every assignment. The matrix
    // policy has one row per silo and one column per assignment: the number of the silo's policy, 0
    // for control silos, and missing for silos that are left out.
    real matrix betas, omega
    real rowvector silo_weight
    real scalar p
    betas = J(cols(policy), n_policies, .)
    for (p = 1; p <= n_policies; p++) betas[., p] = und_betas(products, policy :== p, policy :== 0)
    if (pool == "") return((betas, J(rows(betas), 1, .)))
    omega = J(cols(policy), n_policies, 1)
    if (pool != "equal") {
        if (pool == "treated_obs") silo_weight = products.treated_obs
        else if (pool == "treated_cells") silo_weight = products.treated_cells
        else silo_weight = products.treated_cells :> 0
        for (p = 1; p <= n_policies; p++) omega[., p] = (silo_weight * (policy :== p))'
    }
    return((betas, und_mean_of_defined(betas, omega)))
}

struct und_results scalar und_common_compute(struct und_cells scalar cells, struct und_options scalar opt)
{
    // The aggregate ATT or, with by_policy, the ATT of every policy, from the regression on the silos
    // with that policy and the control silos
    struct und_results scalar results
    struct und_cells scalar own
    struct und_products scalar products
    struct und_effects scalar effects
    real matrix agg, betas, g, drawn, policy, e_resid
    real colvector missing, omega, known, y_resid, ss_d, minimum, placebos
    real rowvector pooled
    real scalar p, n_policies, n_silos
    string scalar pool
    n_policies = rows(cells.policy_names)
    n_silos = rows(cells.silos)
    pool = opt.pool
    agg = J(n_policies, 7, .)
    for (p = 1; p <= n_policies; p++) {
        own = und_select_cells(cells, (cells.policy :== 0) :| (cells.policy :== p))
        agg[p, (1, 2, 3)] = und_common_regression(own, opt.hc)
        // With two silos and two periods the regression fits perfectly, so the standard error comes
        // from the variances of the two silos' differences
        if (rows(own.silo) == 4 & rows(own.silos) == 2 & rows(uniqrows(cells.time)) == 2 & opt.hc == 1 & agg[p, 1] < .) {
            agg[p, 2] = und_two_silo_se(own.var[1], own.var[2])
        }
    }
    if (!any(agg[., 1] :< .)) und_error("Unable to compute the aggregate ATT from the available periods.")

    // The pooled ATT across policies
    products = und_silo_products(cells)
    if (pool != "") {
        omega = J(n_policies, 1, 1)
        for (p = 1; p <= n_policies; p++) {
            if (pool == "treated_obs") omega[p] = products.treated_obs * (cells.policy :== p)
            if (pool == "treated_cells") omega[p] = products.treated_cells * (cells.policy :== p)
            if (pool == "treated_regions") omega[p] = (products.treated_cells :> 0) * (cells.policy :== p)
        }
        agg[., 7] = omega :/ sum(omega)
        known = und_which(agg[., 1] :< .)
        pooled = J(1, 7, .)
        pooled[(1, 2, 3)] = und_mean_estimate(agg[known, 1], agg[known, 7], opt.hc, agg[known, 2], agg[known, 3])
    }

    // Cluster jackknife: every estimate without each of the silos in turn. The ATT of a policy needs
    // two treated silos and an estimate without any one silo. The aggregate and the pooled ATT use
    // the silos that can be left out.
    if (und_enough_silos(sum(cells.policy :> 0), sum(cells.policy :== 0))) {
        policy = J(1, n_silos, cells.policy)
        _diag(policy, .)
        betas = und_policy_betas(products, policy, n_policies, pool)
        for (p = 1; p <= n_policies; p++) {
            if (opt.by_policy & (sum(cells.policy :== p) < 2 | hasmissing(betas[., p]))) continue
            agg[p, (4, 5)] = und_jackknife(betas[., p], agg[p, 1])
        }
        if (pool != "") pooled[(4, 5)] = und_jackknife(betas[., n_policies + 1], pooled[1])
    }

    // Randomization inference: assigns treatment (and the policies) to other sets of silos, as many
    // as were actually treated
    results.nperm = .
    missing = und_which(!und_both_sides(cells))
    if (rows(missing)) {
        und_warn("Randomization inference is not possible. The following silos do not have estimates both before and after treatment: " +
                 und_join(cells.silos[missing]))
    }
    else {
        und_assignments(cells.policy :> 0, cells.policy, opt.nperm, g, drawn)
        results.nperm = rows(g)
        if (n_policies > 1) betas = und_policy_betas(products, drawn', n_policies, pool)
        else {
            // With one policy, every assignment uses all silos. The treatment indicator is the sum
            // over the treated silos of 1(silo, post), so beta for every assignment follows from the
            // residuals of these silo-specific indicators.
            effects = und_two_way_effects(cells, n_silos)
            e_resid = und_partial_out(effects, cells, (und_indicators(cells.silo, n_silos)) :* cells.post)
            y_resid = und_partial_out(effects, cells, cells.lambda)
            ss_d = rowsum((g * quadcross(e_resid, e_resid)) :* g)
            minimum = 1e-11 :* (g * products.weight')
            placebos = (g * quadcross(e_resid, y_resid)) :/ (ss_d :/ (ss_d :> minimum))
            betas = (placebos, placebos)
        }
        for (p = 1; p <= n_policies; p++) agg[p, 6] = und_ri_pvalue(betas[., p], agg[p, 1], opt.ri_kernel_cutoff)
        if (pool != "") pooled[6] = und_ri_pvalue(betas[., n_policies + 1], pooled[1], opt.ri_kernel_cutoff)
    }
    results.agg = (pool != "" ? pooled \ agg : agg)
    results.agg_labels = (opt.by_policy ? cells.policy_names : "")
    if (pool != "") results.agg_labels = "Pooled" \ results.agg_labels
    results.sub = J(0, 7, .)
    results.att_rt = J(0, 6, .)
    return(results)
}

end
