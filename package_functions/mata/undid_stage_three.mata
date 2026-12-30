/*------------------------------------*/
/*undid_stage_three.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Stage three: read the CSV files of all silos, compute the estimates, and show and return them

version 16
mata:

string scalar und_version()
{
    // The version of the Mata code, which _undid_mata.ado checks
    return("3.0.0")
}

// ---------------------------------------------------------------------------------------- //
// ------------------------------- The CSV files of the silos ------------------------------ //
// ---------------------------------------------------------------------------------------- //

struct und_trends {
    // The trends data of all silos, one row per silo and period
    string colvector silo, time_text, treatment_text
    real colvector time, treatment      // dates; treatment is missing for control silos
    real colvector y                    // the outcome that is used, given the option covariates
    real colvector n, var
    string colvector anonymize_size
    string colvector freqs, implementations         // as in the files ("" in files from earlier versions)
    string scalar date_format, freq, weights, covariates, implementation
    real scalar any_rows, has_lambda
}

struct und_diffs {
    // The filled diff_df files of all silos for staggered adoption
    string colvector silo
    real colvector g, t, treat, diff, var, n, n_t
    string colvector anonymize_size
    string scalar date_format, freq, weights, covariates, implementation, start_text, end_text
    real scalar any_rows
}

string colvector und_files(string scalar folder, string scalar pattern)
{
    // The CSV files in the folder with this pattern, in alphabetical order
    string colvector files
    if (!direxists(folder)) und_error("The folder " + folder + " does not exist.")
    files = dir(folder, "files", pattern)
    if (rows(files) == 0) return(J(0, 1, ""))
    return(folder + "/" :+ sort(files, 1))
}

void und_check_repeated_silos(string colvector silos, string colvector files)
{
    // A silo in more than one of the files that are combined, such as a file and a second download of
    // it, is an error. files has the file of every row.
    string matrix pairs
    real colvector k
    if (rows(silos) == 0) return
    pairs = und_unique((silos, files))
    k = und_which(und_match(pairs[., 1], pairs[., 1]) :!= (1::rows(pairs)))
    if (rows(k) == 0) return
    k = und_which(pairs[., 1] :== pairs[k[1], 1])
    und_error("The silo " + pairs[k[1], 1] + " is in more than one CSV file: " + und_join(pairs[k, 2]) +
              ". Keep only one of them in the folder.")
}

string scalar und_used_covariates(string colvector values)
{
    // The covariates, from a silo that ran stage two with covariates
    string scalar chosen
    chosen = und_first_value(select(values, values :!= "none"))
    return(chosen == "" ? "none" : chosen)
}

string scalar und_first_value(string colvector values)
{
    // The first value that is not missing
    real colvector known
    known = und_which((values :!= "") :& (values :!= "NA") :& (values :!= "missing"))
    return(rows(known) ? values[known[1]] : "")
}

struct und_trends scalar und_read_trends(string scalar folder, real scalar covariates, string scalar frame)
{
    struct und_trends scalar trends
    struct und_csv scalar csv
    string colvector files, file, freq, weights, covariate_lists, implementation, formats
    string rowvector needed
    string scalar y_name
    real scalar i, j
    files = und_files(folder, "trends_data_*.csv")
    trends.any_rows = trends.has_lambda = 0
    trends.silo = trends.time_text = trends.treatment_text = trends.anonymize_size = J(0, 1, "")
    trends.y = trends.n = trends.var = J(0, 1, .)
    file = freq = weights = covariate_lists = implementation = formats = J(0, 1, "")
    for (i = 1; i <= rows(files); i++) {
        csv = und_read_csv(files[i], frame)
        needed = ("silo_name", "treatment_time", "time", "mean_outcome", "covariates", "date_format", "freq", "n")
        for (j = 1; j <= cols(needed); j++) {
            if (!und_has_column(csv, needed[j])) und_error(files[i] + " is not a trends data CSV file: it has no column " + needed[j] + ".")
        }
        if (rows(csv.values) == 0) continue
        trends.any_rows = 1
        file = file \ J(rows(csv.values), 1, pathbasename(files[i]))
        trends.silo = trends.silo \ und_column(csv, "silo_name")
        trends.time_text = trends.time_text \ und_column(csv, "time")
        trends.treatment_text = trends.treatment_text \ und_column(csv, "treatment_time")
        // Files from earlier versions only have mean_outcome_residualized, which is only used in plots
        if (und_has_column(csv, "lambda_covariates")) trends.has_lambda = 1
        y_name = "mean_outcome"
        if (covariates) y_name = (und_has_column(csv, "lambda_covariates") ? "lambda_covariates" : "mean_outcome_residualized")
        trends.y = trends.y \ und_number_column(csv, y_name)
        trends.n = trends.n \ und_number_column(csv, "n")
        trends.var = trends.var \ und_number_column(csv, (covariates ? "diff_var_covariates" : "diff_var"))
        trends.anonymize_size = trends.anonymize_size \ und_column(csv, "anonymize_size")
        freq = freq \ und_column(csv, "freq")
        weights = weights \ und_column(csv, "weights")
        covariate_lists = covariate_lists \ und_column(csv, "covariates")
        implementation = implementation \ und_column(csv, "implementation")
        formats = formats \ und_column(csv, "date_format")
    }
    if (!trends.any_rows) return(trends)
    und_check_repeated_silos(trends.silo, file)
    trends.date_format = und_check_date_format(und_first_value(formats), "date_format in the trends data")
    trends.freq = und_first_value(freq)
    trends.freqs = freq
    trends.implementations = implementation
    trends.weights = und_first_value(weights)
    trends.covariates = und_used_covariates(covariate_lists)
    trends.implementation = und_first_value(implementation)
    trends.time = und_parse_dates(trends.time_text, trends.date_format)
    trends.treatment = J(rows(trends.silo), 1, .)
    files = select(trends.treatment_text, strlower(trends.treatment_text) :!= "control")
    if (rows(files)) {
        trends.treatment[selectindex(strlower(trends.treatment_text) :!= "control")] = und_parse_dates(files, trends.date_format)
    }
    return(trends)
}

void und_keep_trends(struct und_trends scalar trends, real colvector keep)
{
    real colvector k
    k = und_which(keep)
    trends.any_rows = rows(k) > 0
    trends.silo = trends.silo[k]
    trends.time_text = trends.time_text[k]
    trends.treatment_text = trends.treatment_text[k]
    trends.time = trends.time[k]
    trends.treatment = trends.treatment[k]
    trends.y = trends.y[k]
    trends.n = trends.n[k]
    trends.var = trends.var[k]
    trends.anonymize_size = trends.anonymize_size[k]
    trends.freqs = trends.freqs[k]
    trends.implementations = trends.implementations[k]
}

struct und_diffs scalar und_read_diffs(string scalar folder, real scalar covariates, string scalar frame)
{
    // Files for common adoption, which earlier versions wrote, are left out
    struct und_diffs scalar diffs
    struct und_csv scalar csv
    string colvector files, file, gt, g, freq, weights, covariate_lists, implementation, formats, starts, ends
    string scalar suffix
    real colvector o
    real scalar i
    files = und_files(folder, "filled_diff_df_*.csv")
    suffix = (covariates ? "_covariates" : "")
    diffs.any_rows = 0
    diffs.silo = diffs.anonymize_size = file = gt = g = freq = weights = covariate_lists = implementation = formats = starts = ends = J(0, 1, "")
    diffs.treat = diffs.diff = diffs.var = diffs.n = diffs.n_t = J(0, 1, .)
    for (i = 1; i <= rows(files); i++) {
        csv = und_read_csv(files[i], frame)
        if (und_has_column(csv, "common_treatment_time") | rows(csv.values) == 0) continue
        (void) und_check_diff_columns(csv)
        diffs.any_rows = 1
        file = file \ J(rows(csv.values), 1, pathbasename(files[i]))
        diffs.silo = diffs.silo \ und_column(csv, "silo_name")
        g = g \ und_column(csv, "gvar")
        gt = gt \ und_column(csv, "gt")
        diffs.treat = diffs.treat \ und_number_column(csv, "treat")
        diffs.diff = diffs.diff \ und_number_column(csv, "diff_estimate" + suffix)
        diffs.var = diffs.var \ und_number_column(csv, "diff_var" + suffix)
        diffs.n = diffs.n \ und_number_column(csv, "n")
        diffs.n_t = diffs.n_t \ und_number_column(csv, "n_t")
        diffs.anonymize_size = diffs.anonymize_size \ und_column(csv, "anonymize_size")
        freq = freq \ und_column(csv, "freq")
        weights = weights \ und_column(csv, "weights")
        covariate_lists = covariate_lists \ und_column(csv, "covariates")
        implementation = implementation \ und_column(csv, "implementation")
        formats = formats \ und_column(csv, "date_format")
        starts = starts \ und_column(csv, "start_time")
        ends = ends \ und_column(csv, "end_time")
    }
    if (!diffs.any_rows) return(diffs)
    und_check_repeated_silos(diffs.silo, file)
    diffs.date_format = und_check_date_format(und_first_value(formats), "date_format in the filled diff_df files")
    diffs.freq = und_first_value(freq)
    diffs.weights = und_first_value(weights)
    diffs.covariates = und_used_covariates(covariate_lists)
    diffs.implementation = und_first_value(implementation)
    diffs.start_text = und_first_value(starts)
    diffs.end_text = und_first_value(ends)
    diffs.g = und_parse_dates(g, diffs.date_format)
    diffs.t = und_parse_dates(substr(gt, strpos(gt, ";") :+ 1, .), diffs.date_format)
    o = order((diffs.g, diffs.t, (1::rows(diffs.g))), (1, 2, 3))
    und_keep_diffs(diffs, o)
    return(diffs)
}

void und_keep_diffs(struct und_diffs scalar diffs, real colvector k)
{
    diffs.any_rows = rows(k) > 0
    diffs.silo = diffs.silo[k]
    diffs.g = diffs.g[k]
    diffs.t = diffs.t[k]
    diffs.treat = diffs.treat[k]
    diffs.diff = diffs.diff[k]
    diffs.var = diffs.var[k]
    diffs.n = diffs.n[k]
    diffs.n_t = diffs.n_t[k]
    diffs.anonymize_size = diffs.anonymize_size[k]
}

// ---------------------------------------------------------------------------------------- //
// ------------------------------------------ Options -------------------------------------- //
// ---------------------------------------------------------------------------------------- //

string rowvector und_agg_names()
{
    return(("cohort", "region", "simple", "rgt", "time", "calendar", "policy", "policy_gt", "policy_cohort", "policy_calendar", "policy_time"))
}

string scalar und_read_agg()
{
    string scalar agg
    string rowvector earlier, current
    agg = strlower(strtrim(subinstr(st_local("agg"), char(34), "")))
    // Names used before version 3.0.0
    earlier = ("g", "gt", "silo", "sgt")
    current = ("cohort", "simple", "region", "rgt")
    if (anyof(earlier, agg)) agg = current[selectindex(earlier :== agg)]
    if (agg == "" | agg == "none") return(agg == "" ? "cohort" : agg)
    st_local("agg", agg)
    return(und_option("agg", "cohort", und_agg_names()))
}

string colvector und_chosen_silos(string scalar option, string colvector silos)
{
    // The silos in only() or omit(), with a warning about names that are not in the data
    string colvector chosen, unknown
    chosen = und_names(st_local(option), silos)
    if (rows(chosen) == 0) return(chosen)
    unknown = select(chosen, und_match(chosen, silos) :== 0)
    if (rows(unknown)) und_warn("The following names in " + option + "() are not silos in the data: " + und_join(unknown))
    return(chosen)
}

string colvector und_silo_policies(string scalar text, string colvector silos, real colvector treated, real scalar by_policy)
{
    // The policy of every silo ("" for control silos), from pairs of a treated silo and its policy.
    // Without treated_policies(), all treated silos have the same policy.
    string colvector given, names, labels, policies, wrong
    real colvector found
    policies = J(rows(silos), 1, "1") :* treated
    given = und_tokens(text)
    if (rows(given) == 1) given = und_tokens(given)
    if (!by_policy | rows(given) == 0) return(policies)
    if (mod(rows(given), 2)) und_error("treated_policies takes pairs of a treated silo and its policy, such as treated_policies(71 A 58 B).")
    names = given[2 :* (1::rows(given) / 2) :- 1]
    labels = given[2 :* (1::rows(given) / 2)]
    if (rows(und_unique(names)) < rows(names)) und_error("treated_policies has more than one policy for the same silo.")
    wrong = select(names, und_match(names, select(silos, treated)) :== 0)
    if (rows(wrong)) und_error("treated_policies names silos that are not treated silos in the data: " + und_join(wrong))
    found = und_match(silos, names)
    wrong = select(silos, treated :& (found :== 0))
    if (rows(wrong)) und_error("treated_policies has no policy for the following treated silos: " + und_join(wrong))
    found = und_which(found)
    policies[found] = labels[und_match(silos[found], names)]
    return(policies)
}

string scalar und_available_weights(string scalar weights, struct und_diffs scalar diffs)
{
    // The weights that can be used given which numbers of observations are in the filled diff_df files
    real scalar n, n_t, has_n, has_n_t
    string scalar chosen
    string colvector absent
    n = (weights == "diff" | weights == "both")
    n_t = (weights == "att" | weights == "both")
    has_n = any(diffs.n :< .)
    has_n_t = any(diffs.n_t :< .)
    chosen = (n & has_n ? (n_t & has_n_t ? "both" : "diff") : (n_t & has_n_t ? "att" : "none"))
    if (chosen != weights) {
        absent = (n & !has_n ? "n" : J(0, 1, "")) \ (n_t & !has_n_t ? "n_t" : J(0, 1, ""))
        und_warn("The selected weights require values for " + und_join(absent, " and ") + " but all of these are missing. Setting weights to " +
                 chosen + ".")
    }
    return(chosen)
}

void und_check_trends(struct und_trends scalar trends, real scalar covariates, string scalar folder)
{
    // Check that the trends data have what the estimates need
    string colvector silos, without
    real colvector treated
    if (!trends.any_rows | !trends.has_lambda) {
        und_error("The trends data CSV files in " + folder + " are missing or come from an earlier version of undid. The silos need to run " +
                  "undid_stage_two with this version.")
    }
    if (covariates) {
        silos = und_unique(trends.silo)
        without = select(silos, und_sums_by(trends.y :< ., und_match(trends.silo, silos), rows(silos)) :== 0)
        if (rows(without)) {
            und_error("No values of lambda_covariates found in the trends data of: " + und_join(without) + ". These silos need to run " +
                      "undid_stage_two with covariates, or set covariates(0).")
        }
    }
    treated = uniqrows(select(trends.treatment, trends.treatment :< .))
    if (any(und_match(treated, trends.time) :== 0)) {
        und_error("No period in the trends data CSV files starts at the treatment time. Rerun undid_stage_two with this version of undid.")
    }
}

void und_check_same_periods(struct und_trends scalar trends)
{
    // Were the files of all silos made with the same empty_diff_df.csv? They then have the same length of a
    // period, and the same periods between the first and the last one that they share. (Files from earlier
    // versions are not compared.)
    string colvector silos, keys, different
    real colvector rows_of, times, usual, own, shared, counts
    real scalar i, u, first, last
    rows_of = und_which((trends.implementations :!= "") :& (trends.implementations :!= "NA"))
    if (rows(rows_of) == 0) return
    silos = und_unique(trends.silo[rows_of])
    keys = J(rows(silos), 1, "")
    for (i = 1; i <= rows(silos); i++) {
        own = und_which(trends.silo :== silos[i])
        keys[i] = trends.freqs[own[1]] + ":" + invtokens(strofreal(sort(trends.time[own], 1))')
    }
    // The most common periods are the usual ones
    counts = J(rows(silos), 1, 0)
    for (i = 1; i <= rows(silos); i++) counts[i] = sum(keys :== keys[i])
    u = selectindex(counts :== max(counts))[1]
    usual = sort(trends.time[und_which(trends.silo :== silos[u])], 1)
    different = J(0, 1, "")
    for (i = 1; i <= rows(silos); i++) {
        if (keys[i] == keys[u]) continue
        times = sort(trends.time[und_which(trends.silo :== silos[i])], 1)
        first = max((times[1], usual[1]))
        last = min((times[rows(times)], usual[rows(usual)]))
        own = select(times, (times :>= first) :& (times :<= last))
        shared = select(usual, (usual :>= first) :& (usual :<= last))
        if (substr(keys[i], 1, strpos(keys[i], ":")) != substr(keys[u], 1, strpos(keys[u], ":")) | own != shared) different = different \ silos[i]
    }
    if (rows(different)) {
        und_error("The files of the following silos were made with another empty_diff_df.csv than those of the other silos, as they have " +
                  "other periods: " + und_join(different) + ". All silos need to run undid_stage_two with the same empty_diff_df.csv.")
    }
}

void und_warn_missing_files(string colvector silos, string colvector used, string scalar name, string scalar used_name)
{
    // Silos that have only one of the two kinds of files, and not the one that is used
    string colvector absent
    absent = und_unique(silos)
    absent = select(absent, und_match(absent, used) :== 0)
    if (rows(absent)) {
        und_warn("The following silos have a " + name + " CSV file but no " + used_name + " CSV file in the folder, so they are left out: " +
                 und_join(absent))
    }
}

// ---------------------------------------------------------------------------------------- //
// ---------------------------------------- Stage three ------------------------------------ //
// ---------------------------------------------------------------------------------------- //

real scalar und_n_treatment_times(real colvector treatment)
{
    if (!any(treatment :< .)) return(0)
    return(rows(uniqrows(select(treatment, treatment :< .))))
}

struct und_differences scalar und_blended_differences(struct und_diffs scalar diffs)
{
    // The differences in the filled diff_df files. The event time is the number of the period t from
    // the treatment time g on.
    struct und_differences scalar d
    real matrix cells
    d.silos = und_unique(diffs.silo)
    d.silo = und_match(diffs.silo, d.silos)
    d.g = diffs.g
    d.t = diffs.t
    cells = uniqrows((diffs.g, diffs.t))
    d.event_time = und_match((d.g, d.t), cells) - und_match(d.g, cells[., 1])
    d.treat = diffs.treat
    d.diff = diffs.diff
    d.var = diffs.var
    d.n = diffs.n
    d.n_t = diffs.n_t
    return(d)
}

struct und_differences scalar und_region_differences(struct und_trends scalar trends)
{
    // The same differences from the time effects in the trends data
    struct und_differences scalar d
    real matrix lambda, n, cells
    real colvector starts, own, cohorts, places, rows_t, rows_pre
    real scalar R, T, i
    d.silos = und_unique(trends.silo)
    d.silo = und_match(trends.silo, d.silos)
    starts = uniqrows(trends.time)
    R = rows(d.silos)
    T = rows(starts)
    lambda = n = J(R * T, 1, .)
    places = (d.silo :- 1) :* T + und_match(trends.time, starts)
    lambda[places] = trends.y
    n[places] = trends.n
    own = und_match(trends.treatment[und_match(d.silos, trends.silo)], starts)
    cohorts = uniqrows(select(own, own))
    cells = J(0, 2, .)
    for (i = 1; i <= rows(cohorts); i++) cells = cells \ (J(T - cohorts[i] + 1, 1, cohorts[i]), (cohorts[i]::T))
    d.silo = vec(J(rows(cells), 1, 1..R))
    cells = J(R, 1, cells)
    rows_t = (d.silo :- 1) :* T + cells[., 2]
    rows_pre = (d.silo :- 1) :* T + cells[., 1] :- 1
    d.g = starts[cells[., 1]]
    d.t = starts[cells[., 2]]
    d.event_time = cells[., 2] - cells[., 1]
    d.treat = (own[d.silo] :> 0) :* (2 :* (own[d.silo] :== cells[., 1]) :- 1)
    d.diff = lambda[rows_t] - lambda[rows_pre]
    d.var = J(rows(d.silo), 1, .)
    d.n = n[rows_t] + n[rows_pre]
    d.n_t = n[rows_t]
    return(d)
}

struct und_cells scalar und_common_cells(struct und_trends scalar trends, string scalar weights, string colvector silos, string colvector policies)
{
    // The time effects under common adoption. Treated silos are left out if they are not observed both
    // before and after treatment.
    struct und_cells scalar cells
    real colvector empty, keep, both
    real scalar n_treated, n_control
    cells.silos = und_unique(trends.silo)
    cells.silo = und_match(trends.silo, cells.silos)
    cells.treated = (trends.treatment[und_match(cells.silos, trends.silo)] :< .)
    n_treated = sum(cells.treated)
    n_control = rows(cells.silos) - n_treated
    if (n_treated == 0 | n_control == 0) {
        und_error("Found " + strofreal(n_control) + " untreated silos and " + strofreal(n_treated) + " treated silos. Unable to compute the aggregate ATT.")
    }
    cells.lambda = trends.y
    cells.n = trends.n
    cells.w = (weights == "none" ? J(rows(trends.n), 1, 1) : trends.n)
    cells.post = (trends.time :>= min(trends.treatment))
    cells.time = und_codes(trends.time)
    cells.var = trends.var[und_match(cells.silos, trends.silo)]

    // Silos without observations in some period have no estimate for it
    empty = (cells.lambda :>= .) :| (cells.w :>= .) :| (cells.w :<= 0)
    if (any(empty)) {
        keep = selectindex(empty)
        und_warn("No estimate or number of observations for the following silos and periods, which are left out: " +
                 und_join(trends.silo[keep] :+ " (" :+ trends.time_text[keep] :+ ")"))
        keep = und_which(!empty)
        if (rows(keep) == 0) und_error("Unable to compute the aggregate ATT from the available periods.")
        cells.silo = cells.silo[keep]
        cells.lambda = cells.lambda[keep]
        cells.n = cells.n[keep]
        cells.w = cells.w[keep]
        cells.post = cells.post[keep]
        cells.time = und_codes(cells.time[keep])
    }
    both = und_both_sides(cells)
    keep = both :| !cells.treated
    if (!all(keep)) {
        und_warn("The following treated silos are not observed both before and after treatment. They are left out of the analysis: " +
                 und_join(select(cells.silos, !keep)))
    }
    keep = keep :& (und_sums_by(J(rows(cells.silo), 1, 1), cells.silo, rows(cells.silos)) :> 0)
    if (!any(keep :& cells.treated)) und_error("Unable to compute the aggregate ATT from the available periods.")
    cells.policy_names = policies[und_match(cells.silos, silos)]
    cells.policy = cells.treated
    both = selectindex(keep :& cells.treated)
    cells.policy[both] = und_codes(cells.policy_names[both])
    cells.policy_names = uniqrows(cells.policy_names[both])
    cells = und_select_cells(cells, keep)
    cells.time = und_codes(cells.time)
    return(cells)
}

void und_stage_three(string scalar frame)
{
    // Called by undid_stage_three.ado, whose options are in local macros with their names
    struct und_options scalar opt
    struct und_trends scalar trends
    struct und_diffs scalar diffs
    struct und_differences scalar d
    struct und_results scalar results
    string colvector silos, policies, chosen, listed
    string scalar date_format, start_date, end_date, covariates, freq, weights
    real colvector treated, keep
    real scalar combine, use_trends, one_time, staggered
    opt.dir_path = subinstr(st_local("dir_path"), "\", "/")
    while (strlen(opt.dir_path) > 1 & substr(opt.dir_path, -1, 1) == "/") opt.dir_path = substr(opt.dir_path, 1, strlen(opt.dir_path) - 1)
    opt.agg = und_read_agg()
    opt.by_policy = (substr(opt.agg, 1, 6) == "policy")
    opt.covariates = und_flag("covariates")
    opt.notyet = und_flag("notyet")
    combine = und_flag("combine_policies")
    opt.nperm = strtoreal(st_local("nperm"))
    if (opt.nperm < 1) und_error("nperm must be greater than 0.")
    opt.verbose = strtoreal(st_local("verbose"))
    if (opt.verbose < 0) und_error("verbose must be 0 (off) or the number of permutations between progress messages.")
    opt.hc = strtoreal(st_local("hc"))
    if (!anyof((0, 1, 2, 3, 4), opt.hc)) und_error("hc must be one of: 0, 1, 2, 3, 4.")
    opt.ri_kernel_cutoff = strtoreal(st_local("ri_kernel_cutoff"))
    if (opt.ri_kernel_cutoff < 0) und_error("ri_kernel_cutoff must not be negative.")
    opt.implementation = und_option("implementation", "", ("", "blended", "region"))
    weights = und_option("weights", "", ("", "none", "diff", "att", "both"))
    opt.pool = und_option("policy_weighting", "equal", ("equal", "treated_obs", "treated_cells", "treated_regions"))
    if (!combine & opt.pool != "equal") und_error("policy_weighting only applies with combine_policies(1).")
    if (!combine | !opt.by_policy) opt.pool = ""

    // Read in and combine the CSV files
    diffs = und_read_diffs(opt.dir_path, opt.covariates, frame)
    trends = und_read_trends(opt.dir_path, opt.covariates, frame)
    if (!diffs.any_rows & !trends.any_rows) und_error("No filled_diff_df_*.csv or trends_data_*.csv files found in: " + opt.dir_path)
    silos = und_unique((diffs.any_rows ? diffs.silo : J(0, 1, "")) \ (trends.any_rows ? trends.silo : J(0, 1, "")))
    treated = J(rows(silos), 1, 0)
    if (diffs.any_rows) treated = treated :| (und_match(silos, select(diffs.silo, diffs.treat :== 1)) :> 0)
    if (trends.any_rows) treated = treated :| (und_match(silos, select(trends.silo, trends.treatment :< .)) :> 0)
    chosen = und_chosen_silos("only", silos)
    keep = (rows(chosen) ? und_match(silos, chosen) :> 0 : J(rows(silos), 1, 1))
    chosen = und_chosen_silos("omit", silos)
    if (rows(chosen)) keep = keep :& (und_match(silos, chosen) :== 0)
    if (!any(keep)) und_error("No data remaining after applying only() and omit(). Check that the silo names match those in the data.")
    if (!all(keep)) {
        chosen = select(silos, keep)
        if (diffs.any_rows) und_keep_diffs(diffs, und_which(und_match(diffs.silo, chosen)))
        if (trends.any_rows) und_keep_trends(trends, und_match(trends.silo, chosen))
    }

    // Which estimates of the silos to use. Under common adoption, there are only the trends data.
    listed = tokens(subinstr((trends.any_rows ? trends.implementation : diffs.implementation), ";", " "))'
    if (opt.implementation == "") opt.implementation = (rows(listed) ? listed[1] : "blended")
    one_time = (trends.any_rows ? und_n_treatment_times(trends.treatment) <= 1 : 1)
    use_trends = (!diffs.any_rows | opt.implementation == "region")
    if (use_trends) {
        und_check_trends(trends, opt.covariates, opt.dir_path)
        if (opt.implementation == "blended" & !one_time) {
            und_error("No filled_diff_df_*.csv files found in: " + opt.dir_path + ". They are needed for implementation(blended). " +
                      "implementation(region) only needs the trends data.")
        }
    }

    if (trends.any_rows) und_check_same_periods(trends)
    if (trends.any_rows & diffs.any_rows) {
        if (use_trends) und_warn_missing_files(diffs.silo, trends.silo, "filled_diff_df", "trends_data")
        else und_warn_missing_files(trends.silo, diffs.silo, "trends_data", "filled_diff_df")
    }

    // Policies, and the weights that can be used
    policies = und_silo_policies(st_local("treated_policies"), silos, treated, opt.by_policy)
    opt.weights = (weights != "" ? weights : strlower(trends.weights != "" ? trends.weights : diffs.weights))
    if (!anyof(("none", "diff", "att", "both"), opt.weights)) opt.weights = "both"

    // The differences of the silos under staggered adoption
    date_format = (trends.any_rows ? trends.date_format : diffs.date_format)
    staggered = 0
    if (!use_trends) {
        opt.weights = und_available_weights(opt.weights, diffs)
        d = und_blended_differences(diffs)
        staggered = 1
    }
    else if (!one_time) {
        d = und_region_differences(trends)
        staggered = 1
    }
    if (staggered) {
        und_prepare_differences(d, opt, date_format)
        // Treated silos without an ATT are left out. If this leaves a single treatment time, it is common
        // adoption, which needs the trends data.
        if (trends.has_lambda & trends.any_rows & und_n_treatment_times(d.own_g) == 1) {
            und_keep_trends(trends, (trends.treatment :>= .) :| (und_match(trends.silo, d.silos) :> 0))
            und_check_trends(trends, opt.covariates, opt.dir_path)
            staggered = 0
        }
    }
    if (und_flag("check_anon_size")) {
        if (trends.any_rows) und_show_anonymize_size(trends.silo, trends.anonymize_size)
        else und_show_anonymize_size(diffs.silo, diffs.anonymize_size)
    }

    if (staggered) {
        if (opt.agg == "none") {
            und_warn("agg cannot be none for staggered adoption. Setting agg to cohort.")
            opt.agg = "cohort"
        }
        chosen = policies[und_match(d.silos, silos)]
        results = und_staggered_compute(d, chosen, uniqrows(select(chosen, chosen :!= "")), opt, date_format)
    }
    else {
        // Common adoption: one regression on the time effects of all silos
        if (opt.notyet) {
            und_warn("notyet is not applicable to a common treatment time.")
            opt.notyet = 0
        }
        opt.agg = (opt.by_policy ? "policy" : "none")
        results = und_common_compute(und_common_cells(trends, opt.weights, silos, policies), opt)
    }

    // The dates of the first and the last period
    if (trends.any_rows) {
        start_date = und_date_text(min(trends.time), date_format)
        end_date = und_date_text(max(trends.time), date_format)
        freq = trends.freq
        covariates = trends.covariates
    }
    else {
        start_date = diffs.start_text
        end_date = diffs.end_text
        freq = diffs.freq
        covariates = diffs.covariates
    }
    covariates = (opt.covariates ? subinstr(covariates, ";", " ") : "none")
    st_local("agg", opt.agg)
    st_local("weights", opt.weights)
    st_local("adoption", (staggered ? "staggered" : "common"))
    st_local("implementation", opt.implementation)
    st_local("covariates_used", covariates)
    st_local("period", freq)
    st_local("start_date", start_date)
    st_local("end_date", end_date)
    st_local("notyet", strofreal(opt.notyet))
    st_local("has_sub", strofreal(rows(results.sub) > 0))
    st_local("has_policies", strofreal(opt.by_policy))
    und_return(results, opt.pool != "")
    und_show(results, opt, covariates, (staggered ? "staggered" : "common"), freq, start_date, end_date)
}

void und_show_anonymize_size(string colvector silo, string colvector size)
{
    string matrix distinct
    real scalar i
    distinct = und_unique((silo, size))
    printf("{txt}Displaying each silo's choice of anonymize_size:\n")
    for (i = 1; i <= rows(distinct); i++) printf("{txt}  %s: {res}%s\n", distinct[i, 1], distinct[i, 2])
}

// ---------------------------------------------------------------------------------------- //
// ----------------------------------- Results and display --------------------------------- //
// ---------------------------------------------------------------------------------------- //

void und_store_matrix(string scalar name, real matrix values, string colvector row_names, string rowvector column_names)
{
    // Store a Stata matrix with row and column names. Stata's names cannot have periods or colons, and
    // have at most 32 characters.
    string colvector labels, used
    string scalar label
    real scalar i, k
    if (rows(values) > st_numscalar("c(max_matdim)")) return
    labels = usubstr(subinstr(subinstr(row_names, ".", "_"), ":", ""), 1, 32)
    used = J(0, 1, "")
    for (i = 1; i <= rows(labels); i++) {
        label = labels[i]
        for (k = 2; anyof(used, label); k++) label = usubstr(labels[i], 1, 28) + "_" + strofreal(k)
        used = used \ label
    }
    st_matrix(name, values)
    st_matrixrowstripe(name, (J(rows(used), 1, ""), used))
    st_matrixcolstripe(name, (J(cols(column_names), 1, ""), column_names'))
}

void und_return(struct und_results scalar results, real scalar pooled)
{
    // Leave the results for undid_stage_three.ado to return: matrices with the names in its macros, and
    // the aggregate estimates in macros
    string rowvector columns, names
    real rowvector top
    real scalar i
    columns = ("ATT", "SE", "pval", "JKNIFE_SE", "JKNIFE_pval", "RI_pval", "W")
    if (rows(results.sub)) und_store_matrix(st_local("table_matrix"), results.sub, results.sub_labels, columns)
    if (rows(results.att_rt)) {
        und_store_matrix(st_local("att_rt_matrix"), results.att_rt, results.att_rt_labels[., 1] :+ " " :+ results.att_rt_labels[., 3],
                         ("ATT", "SE", "pval", "n_t", "n_controls", "event_time"))
    }
    if (st_local("has_policies") == "1") und_store_matrix(st_local("policy_matrix"), results.agg, results.agg_labels, columns)

    // The aggregate ATT, or the pooled one. The ATTs of several policies are only in the matrix.
    top = (pooled | rows(results.agg) == 1 ? results.agg[1, .] : J(1, 7, .))
    names = ("agg_att", "agg_att_se", "agg_att_pval", "agg_att_jknife_se", "agg_att_jknife_pval", "ri_pval_aggregate")
    for (i = 1; i <= 6; i++) st_numscalar(st_local(names[i]), top[i])
    st_local("perms", strofreal(results.nperm, "%18.0g"))
}

void und_show_table(string scalar title, string scalar header, string colvector labels, real matrix values)
{
    // One table of estimates, which fits the default width of the results window unless a label is long
    string scalar line
    real scalar i, width
    width = max((ustrlen(labels) \ ustrlen(header)))
    line = "{txt}{hline " + strofreal(width + 1) + "}{c +}{hline 54}\n"
    printf("{txt}%s\n", title)
    printf(subinstr(line, "+", "TT"))
    printf("{txt}{space %f}{c |}%9s%9s%8s%11s%9s%8s\n", width + 1, "", "", "", "Jackknife", "Jackkn.", "RI")
    printf("{txt}%s{space %f}{c |}%9s%9s%8s%11s%9s%8s\n", header, width + 1 - ustrlen(header), "ATT", "SE", "p-val", "SE", "p-val", "p-val")
    printf(line)
    for (i = 1; i <= rows(labels); i++) {
        printf("{txt}%s{space %f}{c |}{res}%9s%9s%8s%11s%9s%8s\n", labels[i], width + 1 - ustrlen(labels[i]),
               strofreal(values[i, 1], "%9.4f"), strofreal(values[i, 2], "%9.4f"), strofreal(values[i, 3], "%6.3f"),
               strofreal(values[i, 4], "%9.4f"), strofreal(values[i, 5], "%6.3f"), strofreal(values[i, 6], "%6.3f"))
    }
    printf(subinstr(line, "+", "BT"))
}

void und_show(struct und_results scalar results, struct und_options scalar opt, string scalar covariates, string scalar adoption,
              string scalar freq, string scalar start_date, string scalar end_date)
{
    string rowvector names, titles
    string scalar header
    real rowvector top
    real scalar i
    names = und_agg_names()
    titles = ("Treatment Time", "Silo", "Treatment Time;Period", "Silo: Treatment Time;Period", "Periods Post Treatment", "Period", "Policy",
              "Policy: Treatment Time;Period", "Policy: Treatment Time", "Policy: Period", "Policy: Periods Post Treatment")
    printf("\n")
    if (rows(results.sub)) {
        header = titles[selectindex(names :== opt.agg)]
        und_show_table("undid: Sub-Aggregate ATTs", header, results.sub_labels, results.sub)
        printf("\n")
    }
    if (opt.by_policy) {
        und_show_table("undid: ATTs by Policy", "Policy", results.agg_labels, results.agg)
        printf("\n")
    }
    printf("{txt}------------------------------\n")
    printf("{txt}   undid: Aggregate Results\n")
    printf("{txt}------------------------------\n")
    printf("{txt}Adoption: %s\n", adoption)
    if (opt.agg != "none") printf("{txt}Aggregation: %s\n", opt.agg)
    printf("{txt}Weighting: %s\n", opt.weights)
    printf("{txt}Covariates: %s\n", covariates)
    if (adoption == "staggered" & covariates != "none") printf("{txt}Implementation: %s\n", opt.implementation)
    printf("{txt}Periods: %s, from %s to %s\n", freq, start_date, end_date)
    if (rows(results.agg) == 1 | opt.pool != "") {
        top = results.agg[1, .]
        names = ((opt.pool != "" ? "Pooled ATT" : "Aggregate ATT"), "Standard error", "p-value", "Jackknife SE", "Jackknife p-value", "RI p-value")
        for (i = 1; i <= 6; i++) printf("{txt}%s: {res}%s\n", names[i], strofreal(top[i], "%10.0g"))
    }
    printf("{txt}Permutations: {res}%s\n", strofreal(results.nperm, "%18.0g"))
}

end
