/*------------------------------------*/
/*undid_staggered_adoption.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Stage three under staggered adoption.
//
// 1. Differences. For every treatment time g and period t >= g, each silo has the change in its
//    outcome between t and g - 1, the period before g. They come from the filled diff df CSV files
//    (blended) or are differences of the time effects in the trends data CSV files (region). A pair
//    (g, t) is called a cell below.
// 2. ATT(r,t), the effect on treated silo r in period t, is its difference minus the (weighted) mean
//    of the differences of its control silos (Karim, Webb, Austin & Strumpf 2026, eq. 45; Karim &
//    Webb 2026, eq. 48).
// 3. Every subaggregate ATT is a weighted mean of ATT(r,t)'s, and the aggregate ATT a weighted mean
//    of subaggregate ATTs (Karim, Webb, Austin & Strumpf 2026, eq. 46; Karim & Webb 2026, eq. 49).
//
// The jackknife and the randomization inference repeat steps 2 and 3 for many assignments of the
// treatment times to the silos. The differences do not depend on the assignment, so this is done with
// matrix products for all assignments at once.

version 16
mata:

struct und_differences {
    // One row per silo and cell
    string colvector silos        // the names of the silos
    real colvector own_g          // for every silo, its treatment time (missing for never treated)
    real colvector silo, g, t, event_time
    real colvector treat          // 1 for treated silos in the cells of their own treatment time, 0 for
                                  // control silos, and -1 for treated silos in other cells
    real colvector diff, var, n, n_t
    string colvector incomplete   // silos without a difference that randomization inference needs
}

void und_keep_differences(struct und_differences scalar d, real colvector rows_kept)
{
    d.silo = d.silo[rows_kept]
    d.g = d.g[rows_kept]
    d.t = d.t[rows_kept]
    d.event_time = d.event_time[rows_kept]
    d.treat = d.treat[rows_kept]
    d.diff = d.diff[rows_kept]
    d.var = d.var[rows_kept]
    d.n = d.n[rows_kept]
    d.n_t = d.n_t[rows_kept]
}

void und_prepare_differences(struct und_differences scalar d, struct und_options scalar opt, string scalar date_format)
{
    // Select the differences that enter the estimates, and find the silos that are missing
    // differences needed for randomization inference
    real colvector rows_treated, available, cell, complete, used, unused, number, kept, n_rows, own_observed
    real scalar need_n, need_n_t, n_cells
    string colvector labels
    rows_treated = und_which(d.treat :== 1)
    if (rows(rows_treated) == 0) und_error("No treated silos found. Unable to compute any ATTs.")
    d.own_g = J(rows(d.silos), 1, .)
    d.own_g[d.silo[rows_treated]] = d.g[rows_treated]

    // With notyet, silos treated later are controls until their treatment
    if (opt.notyet) d.treat = d.treat + ((d.treat :== -1) :& (d.t :< d.own_g[d.silo]))

    need_n = (opt.weights == "diff" | opt.weights == "both" | opt.implementation == "region")
    need_n_t = (opt.weights == "att" | opt.weights == "both" | opt.pool == "treated_obs" | opt.implementation == "region")
    own_observed = J(rows(d.silos), 1, 0)
    available = (d.diff :< .)
    if (any((d.treat :== 1) :& available)) {
        kept = selectindex((d.treat :== 1) :& available)
        own_observed[d.silo[kept]] = J(rows(kept), 1, 1)
    }
    if (need_n) available = available :& (d.n :< .)
    if (need_n_t) available = available :& (d.n_t :< .)
    if (!all(available)) {
        kept = und_which(!available)
        labels = d.silos[d.silo[kept]] :+ " (" :+ und_date_text(d.g[kept], date_format) :+ ";" :+ und_date_text(d.t[kept], date_format) :+ ")"
        und_warn("No difference is available for " + strofreal(rows(kept)) + " of the " + strofreal(rows(d.silo)) +
                 " combinations of silo and (treatment time;period): " + und_first_few(labels, 5) + ". These are left out.")
        und_keep_differences(d, und_which(available))
    }

    // A cell needs both a treated and a control silo
    n_cells = 0
    if (rows(d.silo)) {
        cell = und_codes((d.g, d.t))
        complete = (und_sums_by(d.treat :== 1, cell, max(cell)) :> 0) :& (und_sums_by(d.treat :== 0, cell, max(cell)) :> 0)
        n_cells = sum(complete)
    }
    if (n_cells == 0) {
        und_error("No treated silo has a difference for the same treatment time and period as a control silo. Unable to compute any ATTs.")
    }
    und_keep_differences(d, und_which(complete[cell, 1]))

    // Treated silos that enter no estimate, as treated or as control silo
    used = (und_sums_by(d.treat :!= -1, d.silo, rows(d.silos)) :> 0)
    unused = und_which((d.own_g :< .) :& !used)
    if (rows(unused)) {
        und_warn("No ATT can be computed for the following treated silos. They are left out of the analysis: " + und_join(d.silos[unused]))
        und_keep_differences(d, und_which(used[d.silo]))
    }
    used = (und_sums_by(J(rows(d.silo), 1, 1), d.silo, rows(d.silos)) :> 0)
    number = runningsum(used)
    d.silo = number[d.silo]
    d.silos = select(d.silos, used)
    d.own_g = select(d.own_g, used)
    own_observed = select(own_observed, used)

    // Randomization inference gives every silo every treatment time, so it needs the difference of
    // every silo in every cell. Every treated silo also needs to be observed in the period before its
    // own treatment.
    n_rows = und_sums_by(J(rows(d.silo), 1, 1), d.silo, rows(d.silos))
    d.incomplete = select(d.silos, (n_rows :< n_cells) :| ((d.own_g :< .) :& !own_observed))
}

struct und_att_rt {
    // The ATT(r,t) of every treated silo and period, in the order of silos, treatment times, periods
    real colvector silo, g, t, event_time, policy
    real colvector att, se, pval, n_t, n_controls
}

struct und_att_rt scalar und_estimate_att_rt(struct und_differences scalar d, real scalar weigh_controls, real scalar hc, real colvector policy)
{
    // The ATT(r,t)'s, with the standard error and p-value of the coefficient on treatment in a
    // regression of the differences of the treated silo and of its controls on an intercept and
    // treatment
    struct und_att_rt scalar a
    real colvector treated, controls, o, cell, v, weight, mean_control, variance, n, single, first
    real scalar n_cells
    real matrix cells
    treated = und_which(d.treat :== 1)
    o = order((und_codes(d.silos)[d.silo[treated]], d.g[treated], d.t[treated]), (1, 2, 3))
    treated = treated[o]
    controls = und_which(d.treat :== 0)
    cells = und_unique((d.g, d.t)[treated, .])
    n_cells = rows(cells)
    cell = und_match((d.g, d.t)[controls, .], cells)
    controls = select(controls, cell)
    cell = select(cell, cell)
    v = (weigh_controls ? d.n[controls] : J(rows(controls), 1, 1))
    weight = und_sums_by(v, cell, n_cells)
    mean_control = und_sums_by(v :* d.diff[controls], cell, n_cells) :/ weight
    n = 1 :+ und_sums_by(J(rows(controls), 1, 1), cell, n_cells)

    // The treated silo is fitted exactly, so it has leverage one, and HC2, HC3 and HC4 are not defined
    variance = und_sums_by((v :* (d.diff[controls] - mean_control[cell, 1])):^2, cell, n_cells) :/ weight:^2
    if (hc == 1) variance = variance :* n :/ (n :- 2)
    if (hc >= 2) variance = J(n_cells, 1, .)

    o = und_match((d.g, d.t)[treated, .], cells)
    a.silo = d.silo[treated]
    a.g = d.g[treated]
    a.t = d.t[treated]
    a.event_time = d.event_time[treated]
    a.policy = policy[a.silo]
    a.n_t = d.n_t[treated]
    a.n_controls = n[o, 1] :- 1
    a.att = d.diff[treated] - mean_control[o, 1]
    a.se = sqrt(variance[o, 1])
    a.pval = und_t_pvalue(a.att :/ a.se, a.n_controls :- 1)

    // With one control silo there are no residuals. The standard error then comes from the variances
    // that the two silos estimated for their differences.
    single = und_which(a.n_controls :== 1)
    if (rows(single)) {
        a.se[single] = a.pval[single] = J(rows(single), 1, .)
        if (hc == 1) {
            first = und_match(o[single], cell)
            a.se[single] = und_two_silo_se(d.var[treated[single]], d.var[controls[first]])
        }
    }
    return(a)
}

// ---------------------------------------------------------------------------------------- //
// ------------------------------- The estimates of any assignment ------------------------- //
// ---------------------------------------------------------------------------------------- //

struct und_model {
    // What the estimates of any assignment of treatment times are computed from: the differences as
    // silo by cell matrices, and the group of every cell. The periods are numbered, and 0 stands for
    // never treated.
    string scalar agg, pool
    real scalar notyet, weigh_atts, n_groups, n_policies
    real colvector own_g, own_policy          // for every silo
    real colvector g, t, cell_group           // for every cell
    real matrix ud, u, n_t, valid, v, vd      // silo by cell
    real colvector sub_group, sub_policy, sub_silo, sub_cell      // for every subaggregate ATT
    real matrix d
}

real matrix und_agg_keys(string scalar agg, real colvector silo, real colvector g, real colvector t, real colvector event_time)
{
    // What each aggregation averages over: its groups have the same values of these columns
    if (agg == "cohort" | agg == "policy_cohort") return(g)
    if (agg == "region") return(silo)
    if (agg == "simple" | agg == "policy_gt") return((g, t))
    if (agg == "rgt") return((silo, g, t))
    if (agg == "time" | agg == "policy_time") return(event_time)
    if (agg == "calendar" | agg == "policy_calendar") return(t)
    return(J(rows(g), 1, 1))
}

void und_control_means(struct und_model scalar model, real matrix g, real matrix means, real matrix defined)
{
    // For every assignment (row of g, the period from which each silo is treated, or 0) and cell, the
    // mean of the control silos' differences, and whether there is any control silo
    real matrix weight, total, is_control
    real colvector times, at_t
    real scalar i
    if (model.notyet) {
        weight = total = J(rows(g), rows(model.t), 0)
        times = uniqrows(model.t)
        for (i = 1; i <= rows(times); i++) {
            at_t = selectindex(model.t :== times[i])
            is_control = (g :== 0) :| (g :> times[i])
            weight[., at_t] = is_control * model.v[., at_t]
            total[., at_t] = is_control * model.vd[., at_t]
        }
    }
    else {
        is_control = (g :== 0)
        weight = is_control * model.v
        total = is_control * model.vd
    }
    defined = (weight :> 0)
    means = editmissing(total :/ weight, 0) :* defined
}

void und_cell_estimates(struct und_model scalar model, real matrix g, real matrix policy, real matrix sub, real matrix agg)
{
    // The estimates for every assignment, for the aggregations that group cells: the subaggregate ATTs,
    // and the ATT of every policy (with one policy, the aggregate ATT) followed by the pooled ATT
    real matrix means, defined, in_group, treated, cell_weight, groups, n_t, total, weight, omega, has_att
    real colvector periods, k, mine
    real scalar i, p, B
    B = rows(g)
    und_control_means(model, g, means, defined)
    periods = uniqrows(model.g)
    sub = J(B, rows(model.sub_group), .)
    agg = J(B, model.n_policies + 1, .)
    omega = J(B, model.n_policies, model.pool == "equal")
    for (p = 1; p <= model.n_policies; p++) {
        total = weight = n_t = J(B, model.n_groups, 0)
        for (i = 1; i <= rows(periods); i++) {
            k = selectindex(model.g :== periods[i])
            in_group = und_indicators(model.cell_group[k], model.n_groups)
            treated = (g :== periods[i]) :& (policy :== p)
            cell_weight = (treated * model.u[., k]) :* defined[., k]
            total = total + ((treated * model.ud[., k]) :* defined[., k] - means[., k] :* cell_weight) * in_group
            weight = weight + cell_weight * in_group
            n_t = n_t + ((treated * model.n_t[., k]) :* defined[., k]) * in_group
            if (model.pool == "treated_cells") {
                omega[., p] = omega[., p] + rowsum((treated * model.valid[., k]) :* defined[., k])
            }
            else if (model.pool == "treated_regions") {
                has_att = (defined[., k] * model.valid[., k]') :> 0
                omega[., p] = omega[., p] + rowsum(treated :* has_att)
            }
        }
        groups = total :/ (weight :/ (weight :> 0))
        mine = und_which(model.sub_policy :== p)
        if (rows(mine)) sub[., mine] = groups[., model.sub_group[mine]]
        agg[., p] = und_mean_of_defined(groups, (model.weigh_atts ? n_t : J(B, model.n_groups, 1)))
        if (model.pool == "treated_obs") omega[., p] = rowsum(n_t)
    }
    if (model.pool != "") agg[., model.n_policies + 1] = und_mean_of_defined(agg[|1, 1 \ ., model.n_policies|], omega)
}

void und_silo_sums(struct und_model scalar model, real matrix g, real matrix means, real matrix defined,
                   real matrix total, real matrix weight, real matrix n_t)
{
    // For every assignment and silo, the sum of the silo's ATT(r,t)'s (times their weights), of these
    // weights, and of the numbers of treated observations. They are zero for silos that the assignment
    // does not treat.
    real matrix treated
    real colvector periods, k
    real scalar i
    total = weight = n_t = J(rows(g), cols(g), 0)
    periods = uniqrows(model.g)
    for (i = 1; i <= rows(periods); i++) {
        k = selectindex(model.g :== periods[i])
        treated = (g :== periods[i])
        weight = weight + treated :* (defined[., k] * model.u[., k]')
        n_t = n_t + treated :* (defined[., k] * model.n_t[., k]')
        total = total + treated :* (defined[., k] * model.ud[., k]' - means[., k] * model.u[., k]')
    }
}

real colvector und_silo_aggregate(struct und_model scalar model, real matrix g)
{
    // Aggregate ATT of agg("region") or agg("rgt") for every assignment
    real matrix means, defined, total, weight, n_t
    und_control_means(model, g, means, defined)
    und_silo_sums(model, g, means, defined, total, weight, n_t)
    if (model.agg == "rgt") return(rowsum(total) :/ rowsum(weight))       // the mean of all ATT(r,t)'s
    return(und_mean_of_defined(total :/ weight, (model.weigh_atts ? n_t : J(rows(g), cols(g), 1))))
}

real colvector und_pick_silos(real matrix candidate, real colvector u)
{
    // Pick one of the silos with a 1 in every row of candidate, given a uniform random number per row.
    // Returns 0 for rows without any.
    real colvector left, pick
    real scalar s
    left = floor(u :* rowsum(candidate)) :+ 1
    pick = J(rows(candidate), 1, 0)
    for (s = 1; s <= cols(candidate); s++) {
        left = left - candidate[., s]
        pick = pick + s :* ((left :== 0) :& candidate[., s])
    }
    return(pick)
}

void und_silo_placebos(struct und_model scalar model, real matrix g, real matrix u, real matrix sub, real matrix agg)
{
    // Estimates of agg("region") and agg("rgt") for every assignment. An assignment does not say which
    // silo takes the place of which treated silo. One of the silos that it gives the same treatment
    // time is therefore picked at random (with the random numbers u, one per assignment and treated
    // silo), and stands in for the treated silo in all of its periods.
    real matrix means, defined, total, weight, n_t, w
    real colvector treated, pick, chosen, mine, places, att
    real scalar j, m, i, k, B
    B = rows(g)
    und_control_means(model, g, means, defined)
    und_silo_sums(model, g, means, defined, total, weight, n_t)
    treated = und_unique(model.sub_silo)
    sub = J(B, rows(model.sub_silo), .)
    w = J(B, rows(model.sub_silo), 0)
    for (j = 1; j <= rows(treated); j++) {
        pick = und_pick_silos((g :== model.own_g[treated[j]]) :& (weight :> 0), u[., j])
        chosen = und_which(pick :> 0)
        if (rows(chosen) == 0) continue
        pick = pick[chosen]
        mine = selectindex(model.sub_silo :== treated[j])
        for (m = 1; m <= rows(mine); m++) {
            i = mine[m]
            if (model.agg == "region") {
                // The places of (row, column) pairs in a matrix stored row by row
                places = (chosen :- 1) :* cols(g) + pick
                sub[chosen, i] = vec(total')[places] :/ vec(weight')[places]
                w[chosen, i] = vec(n_t')[places]
            }
            else {
                k = model.sub_cell[i]
                att = model.d[pick, k] - means[chosen, k]
                sub[chosen, i] = att :/ (defined[chosen, k] :& model.valid[pick, k])
                w[chosen, i] = model.n_t[pick, k]
            }
        }
    }
    agg = und_mean_of_defined(sub, (model.weigh_atts ? w : J(B, cols(sub), 1)))
}

// ---------------------------------------------------------------------------------------- //
// --------------------------------------- Estimates --------------------------------------- //
// ---------------------------------------------------------------------------------------- //

real colvector und_silo_rank(string colvector silos)
{
    // The place of every silo in the output: names first, then numbers in numerical order
    real colvector number, o, rank
    number = strtoreal(silos)
    number = (number :< .) :* (floor(number) :== number)
    o = order((number, und_codes(strlower(silos)) :* !number, editmissing(strtoreal(silos), 0) :* number, (1::rows(silos))), (1, 2, 3, 4))
    rank = J(rows(silos), 1, .)
    rank[o] = 1::rows(silos)
    return(rank)
}

struct und_results scalar und_staggered_compute(struct und_differences scalar d, string colvector policies, string colvector policy_names,
                                                struct und_options scalar opt, string scalar date_format)
{
    // Everything for staggered adoption. policies is the policy of every silo ("" for control silos),
    // and policy_names are the names of the policies in sorted order.
    struct und_results scalar results
    struct und_att_rt scalar a
    struct und_model scalar model
    real matrix keys, groups, cells, agg, sub, jack_sub, jack_agg
    real colvector policy, u, group_of, policy_of, rows_here, n_t, sub_weight, omega, own_policies
    real rowvector pooled
    real scalar weigh_atts, i, p, n_groups
    string colvector labels, names
    weigh_atts = (opt.weights == "att" | opt.weights == "both")
    policy = und_match(policies, policy_names)
    a = und_estimate_att_rt(d, (opt.weights == "diff" | opt.weights == "both"), opt.hc, policy)
    u = (weigh_atts ? a.n_t : J(rows(a.att), 1, 1))

    // The groups of ATT(r,t)'s that are averaged, in the order of the output
    keys = a.policy, und_agg_keys(opt.agg, (opt.agg == "region" ? und_silo_rank(d.silos) : und_codes(d.silos))[a.silo], a.g, a.t, a.event_time)
    groups = uniqrows(keys)
    n_groups = rows(groups)
    group_of = und_match(keys, groups)

    // Subaggregate ATTs, and the aggregate ATT (one per policy for the policy aggregations)
    sub = J(n_groups, 7, .)
    for (i = 1; i <= n_groups; i++) {
        rows_here = selectindex(group_of :== i)
        sub[i, (1, 2, 3)] = und_mean_estimate(a.att[rows_here], u[rows_here], opt.hc, a.se[rows_here], a.pval[rows_here])
    }
    n_t = und_sums_by(a.n_t, group_of, n_groups)
    own_policies = uniqrows(a.policy)                  // the policies that have an ATT
    policy_of = und_match(groups[., 1], own_policies)
    sub_weight = (weigh_atts ? n_t : J(n_groups, 1, 1))
    agg = J(rows(own_policies), 7, .)
    omega = J(rows(own_policies), 1, 1)
    for (p = 1; p <= rows(own_policies); p++) {
        rows_here = selectindex(policy_of :== p)
        agg[p, (1, 2, 3)] = und_mean_estimate(sub[rows_here, 1], sub_weight[rows_here], opt.hc, sub[rows_here, 2], sub[rows_here, 3])
        if (weigh_atts) sub[rows_here, 7] = sub_weight[rows_here] :/ sum(sub_weight[rows_here])
        rows_here = selectindex(a.policy :== own_policies[p])
        if (opt.pool == "treated_obs") omega[p] = sum(a.n_t[rows_here])
        if (opt.pool == "treated_cells") omega[p] = rows(rows_here)
        if (opt.pool == "treated_regions") omega[p] = rows(uniqrows(a.silo[rows_here]))
    }
    pooled = J(1, 7, .)
    if (opt.pool != "") {
        agg[., 7] = omega :/ sum(omega)
        pooled[(1, 2, 3)] = und_mean_estimate(agg[., 1], agg[., 7], opt.hc, agg[., 2], agg[., 3])
    }

    // Jackknife and randomization inference for all of these
    model = und_make_model(d, a, groups, policy, own_policies, opt)
    und_staggered_jackknife(model, a, group_of, sub[., 1], (agg[., 1] \ pooled[1]), opt.by_policy, jack_sub, jack_agg)
    sub[., (4, 5)] = jack_sub
    agg = agg \ pooled
    agg[., (4, 5)] = jack_agg
    results.nperm = .
    if (rows(d.incomplete)) {
        und_warn("Randomization inference is not possible. The following silos are missing differences that it needs: " + und_join(d.incomplete))
    }
    else und_staggered_ri(model, opt, sub, agg, results.nperm)

    // Labels
    names = policy_names[own_policies]
    p = rows(own_policies)
    results.agg = (opt.pool != "" ? agg[p + 1, .] \ agg[|1, 1 \ p, 7|] : agg[|1, 1 \ p, 7|])
    results.agg_labels = (opt.pool != "" ? "Pooled" \ names : (opt.by_policy ? names : ""))
    rows_here = und_match((1::n_groups), group_of)     // one ATT(r,t) of every group
    if (opt.agg == "region") labels = d.silos[a.silo[rows_here]]
    else if (anyof(("time", "policy_time"), opt.agg)) labels = strofreal(a.event_time[rows_here])
    else if (anyof(("calendar", "policy_calendar"), opt.agg)) labels = und_date_text(a.t[rows_here], date_format)
    else {
        labels = und_date_text(a.g[rows_here], date_format)
        if (!anyof(("cohort", "policy_cohort"), opt.agg)) labels = labels :+ ";" :+ und_date_text(a.t[rows_here], date_format)
        if (opt.agg == "rgt") labels = d.silos[a.silo[rows_here]] :+ ": " :+ labels
    }
    if (opt.by_policy) labels = policy_names[groups[., 1], 1] :+ ": " :+ labels
    results.sub = (opt.agg == "policy" ? J(0, 7, .) : sub)
    results.sub_labels = (opt.agg == "policy" ? J(0, 1, "") : labels)
    results.att_rt = (a.att, a.se, a.pval, a.n_t, a.n_controls, a.event_time)
    results.att_rt_labels = (d.silos[a.silo], und_date_text((a.g, a.t), date_format))
    return(results)
}

real matrix und_by_cell(real colvector values, real colvector places, real scalar n_silos, real scalar n_cells)
{
    // Values of silos and cells as a silo by cell matrix, with 0 where there is no difference
    real colvector all
    all = J(n_silos * n_cells, 1, 0)
    all[places] = values
    return(colshape(all, n_cells))
}

struct und_model scalar und_make_model(struct und_differences scalar d, struct und_att_rt scalar a, real matrix groups, real colvector policy,
                                       real colvector own_policies, struct und_options scalar opt)
{
    struct und_model scalar model
    real matrix cells, keys, cell_groups
    real colvector dates, places, others
    real scalar R, C, i
    model.agg = opt.agg
    model.pool = opt.pool
    model.notyet = opt.notyet
    model.weigh_atts = (opt.weights == "att" | opt.weights == "both")
    dates = uniqrows(d.g \ d.t \ select(d.own_g, d.own_g :< .))
    cells = uniqrows((a.g, a.t, a.event_time))
    R = rows(d.silos)
    C = rows(cells)
    places = (d.silo :- 1) :* C + und_match((d.g, d.t), cells[., (1, 2)])
    model.valid = und_by_cell(J(rows(d.silo), 1, 1), places, R, C)
    model.d = und_by_cell(d.diff, places, R, C)
    model.n_t = (model.weigh_atts | opt.pool == "treated_obs" ? und_by_cell(d.n_t, places, R, C) : model.valid)
    model.u = (model.weigh_atts ? model.n_t : model.valid)
    model.v = (opt.weights == "diff" | opt.weights == "both" ? und_by_cell(d.n, places, R, C) : model.valid)
    model.ud = model.u :* model.d
    model.vd = model.v :* model.d
    model.g = und_match(cells[., 1], dates)
    model.t = und_match(cells[., 2], dates)
    model.own_g = und_match(d.own_g, dates)

    // Policies without any estimate come after the others
    others = J(0, 1, .)
    for (i = 1; i <= max(policy); i++) if (!anyof(own_policies, i) & anyof(policy, i)) others = others \ i
    model.own_policy = und_match(policy, own_policies \ others)
    model.n_policies = rows(own_policies)

    // The group of every cell, for the aggregations that group cells, and the group and policy, silo,
    // and cell of every subaggregate ATT
    model.sub_policy = und_match(groups[., 1], own_policies)
    if (opt.agg == "region" | opt.agg == "rgt") {
        i = (opt.agg == "region")
        model.sub_silo = und_match(groups[., 2], (i ? und_silo_rank(d.silos) : und_codes(d.silos)))
        model.sub_cell = (i ? J(rows(groups), 1, .) : und_match(groups[|1, 3 \ ., 4|], cells[., (1, 2)]))
        return(model)
    }
    keys = und_agg_keys(opt.agg, J(C, 1, .), cells[., 1], cells[., 2], cells[., 3])
    cell_groups = uniqrows(keys)
    model.cell_group = und_match(keys, cell_groups)
    model.n_groups = rows(cell_groups)
    model.sub_group = und_match(groups[|1, 2 \ ., .|], cell_groups)
    return(model)
}

void und_staggered_jackknife(struct und_model scalar model, struct und_att_rt scalar a, real colvector group_of, real colvector sub_att,
                             real colvector agg_att, real scalar by_policy, real matrix jack_sub, real matrix jack_agg)
{
    // Jackknife standard errors and p-values: every estimate is computed again without each of the
    // silos in turn. The last row of the aggregate results is the pooled ATT.
    real matrix is_control, g, policy, sub, agg
    real colvector att_cell
    real scalar n, i, p
    jack_sub = J(rows(sub_att), 2, .)
    jack_agg = J(rows(agg_att), 2, .)
    n = rows(model.own_g)

    // Which silos are controls in which cells
    is_control = model.valid :& ((J(1, rows(model.t), model.own_g) :== 0) :| (model.notyet :& (J(1, rows(model.t), model.own_g) :> model.t')))
    att_cell = und_att_cells(model, a)
    if (!und_enough_silos(rows(uniqrows(a.silo)), sum(rowsum(is_control[., att_cell]) :> 0))) return

    // Row s leaves out silo s, as a treated and as a control silo
    g = J(n, 1, model.own_g')
    policy = J(n, 1, model.own_policy')
    _diag(g, -1)
    if (model.agg == "region" | model.agg == "rgt") {
        jack_agg[1, .] = und_jackknife(und_silo_aggregate(model, g), agg_att[1])
        return
    }
    und_cell_estimates(model, g, policy, sub, agg)

    // A subaggregate ATT, or the ATT of a policy, needs two treated and two control silos, and an
    // estimate without any one silo. The aggregate and the pooled ATT use the silos that can be left out.
    for (i = 1; i <= rows(sub_att); i++) {
        if (hasmissing(sub[., i]) | !und_enough_in_group(a, is_control, att_cell, group_of :== i)) continue
        jack_sub[i, .] = und_jackknife(sub[., i], sub_att[i])
    }
    if (!by_policy) {
        jack_agg[1, .] = und_jackknife(agg[., 1], agg_att[1])
        return
    }
    for (p = 1; p <= model.n_policies; p++) {
        if (hasmissing(agg[., p]) | !und_enough_in_group(a, is_control, att_cell, model.sub_policy[group_of, 1] :== p)) continue
        jack_agg[p, .] = und_jackknife(agg[., p], agg_att[p])
    }
    if (model.pool != "") jack_agg[rows(agg_att), .] = und_jackknife(agg[., model.n_policies + 1], agg_att[rows(agg_att)])
}

real colvector und_att_cells(struct und_model scalar model, struct und_att_rt scalar a)
{
    // The cell of every ATT(r,t). The cells are the distinct (g, t) of the ATT(r,t)'s in sorted order.
    return(und_codes((a.g, a.t)))
}

real scalar und_enough_in_group(struct und_att_rt scalar a, real matrix is_control, real colvector att_cell, real colvector in_group)
{
    // Whether at least two treated and two control silos are behind these ATT(r,t)'s
    real colvector rows_here
    rows_here = selectindex(in_group)
    return(rows(uniqrows(a.silo[rows_here])) >= 2 & sum(rowsum(is_control[., att_cell[rows_here]]) :> 0) >= 2)
}

void und_staggered_ri(struct und_model scalar model, struct und_options scalar opt, real matrix sub, real matrix agg, real scalar nperm)
{
    // Randomization inference p-values (column 6 of sub and agg): every estimate is computed again for
    // other assignments of the treatment times (and policies) to the silos
    real matrix g, policy, u, sub_batch, agg_batch, sub_all, agg_all
    real scalar first, last, i, silo_level, next_message
    und_assignments(model.own_g, model.own_policy, opt.nperm, g, policy)
    nperm = rows(g)
    if (nperm == 0) return
    silo_level = (model.agg == "region" | model.agg == "rgt")
    if (silo_level) u = und_uniform(nperm, rows(und_unique(model.sub_silo)))
    sub_all = J(nperm, rows(sub), .)
    agg_all = J(nperm, rows(agg), .)

    // In batches of at most 500, to limit the memory used. A batch also ends wherever a progress message
    // is due.
    next_message = (opt.verbose ? opt.verbose : .)
    for (first = 1; first <= nperm; first = last + 1) {
        last = min((first + 499, nperm, next_message))
        if (silo_level) {
            und_silo_placebos(model, g[|first, 1 \ last, .|], u[|first, 1 \ last, .|], sub_batch, agg_batch)
            agg_all[|first, 1 \ last, 1|] = agg_batch
        }
        else {
            und_cell_estimates(model, g[|first, 1 \ last, .|], policy[|first, 1 \ last, .|], sub_batch, agg_batch)
            agg_all[|first, 1 \ last, .|] = agg_batch
        }
        sub_all[|first, 1 \ last, .|] = sub_batch
        if (last == next_message) {
            printf("{txt}Completed %f of %f permutations\n", last, nperm)
            displayflush()
            next_message = next_message + opt.verbose
        }
    }
    for (i = 1; i <= rows(sub); i++) sub[i, 6] = und_ri_pvalue(sub_all[., i], sub[i, 1], opt.ri_kernel_cutoff)
    for (i = 1; i <= rows(agg); i++) agg[i, 6] = und_ri_pvalue(agg_all[., i], agg[i, 1], opt.ri_kernel_cutoff)
}

end
