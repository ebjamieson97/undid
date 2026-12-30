/*------------------------------------*/
/*undid_inference.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Standard errors, jackknife, and randomization inference, for common and for staggered adoption.
//
// The jackknife and the randomization inference recompute every estimate many times: once without
// each silo, and once for every other assignment of the treatment times to the silos. The silos' own
// estimates do not depend on the assignment, so all of these are computed at once with matrix
// products instead of one at a time.

version 16
mata:

real colvector und_t_pvalue(real colvector statistic, real colvector df)
{
    // Two-sided p-values of t statistics
    return(2 :* ttail(df, abs(statistic)) :/ (df :> 0))
}

real colvector und_hc_omega(real colvector resid, real colvector h, real scalar n, real scalar k, real scalar hc)
{
    // Diagonal of omega for this type of HCCME: the squared residuals with the adjustment for the
    // number of observations n and of coefficients k (HC1) or for the leverages h (HC2 to HC4)
    if (hc == 0) return(resid:^2)
    if (hc == 1) return((n / (n - k)) :* resid:^2)
    if (hc == 2) return(resid:^2 :/ (1 :- h))
    if (hc == 3) return(resid:^2 :/ (1 :- h):^2)
    return(resid:^2 :/ (1 :- h):^rowmin((J(rows(h), 1, 4), h :/ mean(h))))
}

real colvector und_two_silo_se(real colvector var_1, real colvector var_2)
{
    // Standard errors of the difference between two silos' estimates from their variances. A
    // variance of zero is not a sensible estimate, so it gives a missing value.
    real colvector smaller
    smaller = rowmin((var_1, var_2))
    return(sqrt(var_1 + var_2) :/ (smaller :> 1e-20 :* rowmax((var_1, var_2))))
}

real rowvector und_mean_estimate(real colvector x, real colvector weights, real scalar hc, real colvector se, real colvector pval)
{
    // The weighted mean of estimates x, with the standard error and p-value from a regression of
    // them on a constant. The mean of a single estimate keeps the estimate's own standard error and
    // p-value.
    real colvector w
    real scalar n, att, se_mean
    n = rows(x)
    if (n == 1) return((x, se, pval))
    w = weights :/ quadsum(weights)
    att = quadsum(w :* x)
    se_mean = sqrt(quadsum(w:^2 :* und_hc_omega(x :- att, w, n, 1, hc), 1))
    return((att, se_mean, und_t_pvalue(att / se_mean, n - 1)))
}

real colvector und_mean_of_defined(real matrix values, real matrix weights)
{
    // Row by row, the weighted mean of the values that are not missing
    real matrix w
    if (!hasmissing(values)) return(rowsum(weights :* values) :/ rowsum(weights))
    w = weights :* (values :< .)
    return(rowsum(w :* editmissing(values, 0)) :/ rowsum(w))
}

// ---------------------------------------------------------------------------------------- //
// --------------------------------------- Jackknife --------------------------------------- //
// ---------------------------------------------------------------------------------------- //

real rowvector und_jackknife(real colvector estimates, real scalar att)
{
    // Cluster jackknife standard error and p-value from the estimates without each of the silos,
    // centered at their mean (Karim, Webb, Austin & Strumpf 2026, eq. 10). The p-value is that of
    // the full-sample estimate att, from a t distribution with n - 1 degrees of freedom.
    real colvector defined
    real scalar n, se
    defined = select(estimates, estimates :< .)
    n = rows(defined)
    if (n < 2) return((., .))
    se = sqrt(quadsum((defined :- mean(defined)):^2) * ((n - 1) / n))
    return((se, und_t_pvalue(att / se, n - 1)))
}

real scalar und_enough_silos(real scalar n_treated, real scalar n_control)
{
    if (n_treated >= 2 & n_control >= 2) return(1)
    und_warn("At least 2 treated silos and 2 control silos are needed for the jackknife.")
    return(0)
}

// ---------------------------------------------------------------------------------------- //
// -------------------------------- Randomization inference -------------------------------- //
// ---------------------------------------------------------------------------------------- //

real scalar und_ri_pvalue(real colvector placebos, real scalar att, real scalar ri_kernel_cutoff)
{
    // Randomization inference p-value of the estimate att, given the estimates under other
    // assignments. It is kernel-smoothed if fewer than ri_kernel_cutoff assignments were used.
    real colvector t, defined
    real scalar n, sd, largest
    defined = select(placebos, placebos :< .)
    n = rows(defined)
    if (n == 0 | att >= .) return(.)
    t = abs(defined)
    largest = max(t)

    // Racine and MacKinnon (2007): smooths the indicator |placebo| >= |att|, as few assignments
    // give only a few possible p-values. It needs placebos that vary.
    if (rows(placebos) >= 2 & rows(placebos) < ri_kernel_cutoff & n >= 2) {
        sd = sqrt(quadvariance(defined))
        if (sd > sqrt(epsilon(1)) * largest) {
            return(1 - mean(normal((abs(att) :- t) :/ (1.575 * sd * n^(-4 / 9)))))
        }
    }

    // MacKinnon and Webb (2020). Ties count as at least as large, and estimates that differ by less
    // than the tolerance are equal up to rounding error.
    return((1 + sum(t :>= abs(att) - sqrt(epsilon(1)) * max((abs(att), largest)))) / (1 + n))
}

// An assignment gives every silo a label: its treatment time and policy, or "never treated". The
// other assignments are the distinct rearrangements of the actual labels. They are numbered 0, 1,
// 2, ... in lexicographic order, so that drawing distinct numbers gives distinct assignments (Knuth,
// The Art of Computer Programming, Vol. 4A, Section 7.2.1.2).

real matrix und_times_over(real matrix total, real matrix count, real scalar remaining)
{
    // total * count / remaining, which is known to be an integer, without rounding error for
    // totals below 2^53: with total = q * remaining + m it is q * count + m * count / remaining,
    // where every product is a small enough integer
    real matrix q
    q = floor(total :/ remaining)
    return(q :* count + ((total - q :* remaining) :* count) :/ remaining)
}

real scalar und_n_arrangements(real rowvector counts)
{
    // Number of distinct arrangements of a multiset with these label counts, or missing if there
    // are 2^53 or more, which a double does not hold exactly
    real scalar j, i, total, placed
    total = 1
    placed = 0
    for (j = 1; j <= cols(counts); j++) {
        // multiply by the binomial coefficient (placed + counts[j] over counts[j])
        for (i = 1; i <= counts[j]; i++) {
            placed++
            if (total * (placed / i) >= 2^53) return(.)
            total = und_times_over(total, placed, i)
        }
    }
    return(total)
}

real matrix und_unrank_arrangements(real colvector ranks, real rowvector label_counts)
{
    // The arrangements with these numbers (0-based, lexicographic order) of a multiset with
    // label_counts[j] copies of label j: one row per arrangement with the label of each position.
    // Of the `total` arrangements of what is left, total * counts[j] / remaining start with
    // label j; skip those blocks until the number falls inside one.
    real matrix counts, arrangements
    real colvector k, total, open, block, inside
    real scalar position, j, remaining, B
    B = rows(ranks)
    remaining = sum(label_counts)
    counts = J(B, 1, label_counts)
    k = ranks
    total = J(B, 1, und_n_arrangements(label_counts))
    arrangements = J(B, remaining, 0)
    for (position = 1; position <= cols(arrangements); position++) {
        open = J(B, 1, 1)
        for (j = 1; j <= cols(label_counts); j++) {
            block = und_times_over(total, counts[., j], remaining)
            inside = open :& (k :< block)
            arrangements[., position] = arrangements[., position] + j :* inside
            counts[., j] = counts[., j] - inside
            open = open :& !inside
            k = k - block :* open
            total = total :* !inside + block :* inside
        }
        remaining--
    }
    return(arrangements)
}

real scalar und_rank_arrangement(real colvector arrangement, real rowvector label_counts)
{
    // Position (0-based) of an arrangement in the order und_unrank_arrangements uses; needed
    // once, to exclude the observed assignment from the draws
    real rowvector counts
    real scalar i, j, remaining, total, position
    counts = label_counts
    remaining = sum(counts)
    total = und_n_arrangements(counts)
    position = 0
    for (i = 1; i <= rows(arrangement); i++) {
        for (j = 1; j < arrangement[i]; j++) position = position + und_times_over(total, counts[j], remaining)
        total = und_times_over(total, counts[arrangement[i]], remaining)
        counts[arrangement[i]] = counts[arrangement[i]] - 1
        remaining--
    }
    return(position)
}

real colvector und_floyd_sample(real scalar M, real scalar B)
{
    // B distinct integers drawn uniformly from 0:M-1 in exactly B steps (Bentley & Floyd 1987,
    // "Programming pearls: a sample of brilliance", CACM 30(9))
    transmorphic chosen
    real colvector sample
    real scalar j, b, value
    chosen = asarray_create("real")
    sample = J(B, 1, .)
    b = 0
    for (j = M - B; j <= M - 1; j++) {
        value = runiformint(1, 1, 0, j)
        if (asarray_contains(chosen, value)) value = j
        asarray(chosen, value, 1)
        b++
        sample[b] = value
    }
    return(sample)
}

real matrix und_shuffled_arrangements(real colvector arrangement, real scalar B)
{
    // B distinct random rearrangements of the labels, none equal to `arrangement`, for multisets
    // with too many arrangements to number: random shuffles, of which repeats (hardly ever any)
    // and the observed arrangement are discarded, so every other arrangement is equally likely
    real matrix draws, more
    real colvector o, repeated
    real scalar b, R, n
    R = rows(arrangement)
    draws = J(0, R, .)
    while (rows(draws) < B) {
        n = B - rows(draws)
        more = runiform(n, R)
        for (b = 1; b <= n; b++) more[b, .] = arrangement[order(more[b, .]', 1)]'
        draws = draws \ more

        // discard repeats, keeping the first of each
        o = order((draws, (1::rows(draws))), (1..R + 1))
        repeated = J(rows(draws), 1, 0)
        if (rows(draws) > 1) {
            repeated[o[|2 \ .|]] = rowsum(draws[o[|2 \ .|], .] :!= draws[o[|1 \ rows(o) - 1|], .]) :== 0
        }
        repeated = repeated :| (rowsum(draws :!= arrangement') :== 0)
        if (any(repeated)) draws = select(draws, !repeated)
    }
    return(draws)
}

real matrix und_uniform(real scalar r, real scalar c)
{
    // Uniform random numbers, in a function of their own that the tests can replace
    return(runiform(r, c))
}

void und_assignments(real colvector g_actual, real colvector policy_actual, real scalar nperm, real matrix g, real matrix policy)
{
    // Draw other assignments of the treatment times and policies to the silos. A silo's treatment
    // time and policy move together. g_actual is the period from which each silo is treated (0 for
    // never), and policy_actual the number of its policy (0 for control silos). Returns both as
    // matrices with one row per assignment. If there are at most nperm other assignments, all of
    // them are used.
    real matrix labels, drawn
    real colvector arrangement, ranks
    real rowvector counts
    real scalar j, n, total, n_used
    n = rows(g_actual)
    labels = uniqrows((g_actual, policy_actual))
    arrangement = und_match((g_actual, policy_actual), labels)
    counts = J(1, rows(labels), 0)
    for (j = 1; j <= rows(labels); j++) counts[j] = sum(arrangement :== j)
    total = und_n_arrangements(counts)
    n_used = nperm
    if (total < . & nperm > total - 1) {
        n_used = total - 1
        und_warn("nperm was set to " + strofreal(nperm, "%18.0g") + " but only " + strofreal(n_used, "%18.0g") +
                 " exist. Setting nperm to " + strofreal(n_used, "%18.0g") + ".")
    }
    if (n_used < 399) und_warn("nperm is less than 399.")
    if (total >= .) drawn = und_shuffled_arrangements(arrangement, n_used)
    else {
        if (total == 1) ranks = J(0, 1, .)
        else if (n_used == total - 1) ranks = 0::(total - 2)
        else ranks = und_floyd_sample(total - 1, n_used)
        // Skip the number of the actual assignment
        ranks = ranks + (ranks :>= und_rank_arrangement(arrangement, counts))
        drawn = und_unrank_arrangements(ranks, counts)
    }
    g = policy = J(rows(drawn), n, .)
    if (rows(drawn) == 0) return
    for (j = 1; j <= n; j++) {
        g[., j] = labels[drawn[., j], 1]
        policy[., j] = labels[drawn[., j], 2]
    }
}

end
