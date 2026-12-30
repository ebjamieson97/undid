/*------------------------------------*/
/*undid_stage_two.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Stage two: a silo's filled_diff_df and trends_data CSV files

version 16
mata:

real colvector und_time_variable(string scalar name, string scalar touse, string scalar date_format)
{
    // The dates of the observations, from a string variable in this date format, a Stata date
    // variable, or a numeric variable with years
    real colvector t
    if (st_isstrvar(name)) {
        if (date_format == "") und_error("silo_date_format must be specified, as " + name + " is a string variable.")
        return(und_parse_dates(st_sdata(., name, touse), und_check_date_format(date_format, "silo_date_format")))
    }
    t = st_data(., name, touse)
    if (substr(st_varformat(name), 1, 3) == "%td" | substr(st_varformat(name), 1, 2) == "%d") return(floor(t))
    if (substr(st_varformat(name), 1, 3) == "%tm") return(dofm(t))
    if (any((t :!= floor(t)) :| (t :< 1000) :| (t :> 9999))) {
        und_error(name + " must be a string variable in the date format silo_date_format, a daily or monthly date variable, or a variable with years.")
    }
    return(mdy(1, 1, t))
}

void und_covariate_columns(string colvector covariates, string colvector factors, string scalar touse, real matrix x, string rowvector names)
{
    // The covariates as numbers. String variables and the variables listed in factor() are
    // categorical: each is replaced by one indicator per category except the first in sorted order.
    transmorphic colvector values, categories
    string colvector single, labels
    real scalar i, k
    x = J(rows(st_data(., touse, touse)), 0, .)
    names = J(1, 0, "")
    single = J(0, 1, "")
    for (i = 1; i <= rows(covariates); i++) {
        values = st_isstrvar(covariates[i]) ? st_sdata(., covariates[i], touse) : st_data(., covariates[i], touse)
        if (!st_isstrvar(covariates[i]) & !anyof(factors, covariates[i])) {
            x = x, values
            names = names, covariates[i]
            continue
        }
        categories = uniqrows(values)
        if (rows(categories) < 2) {
            single = single \ covariates[i]
            continue
        }
        labels = (eltype(categories) == "string" ? categories : strofreal(categories, "%18.0g"))
        for (k = 2; k <= rows(categories); k++) {
            x = x, (values :== categories[k])
            names = names, (covariates[i] + "_" + labels[k])
        }
    }
    if (rows(single)) {
        und_warn("The following covariates have only one category in this silo and were dropped: " + und_join(single))
    }
}

real colvector und_count(real colvector n, real scalar anonymize_size)
{
    // Numbers of observations, rounded to multiples of anonymize_size if that is not 0
    if (!anonymize_size) return(n)
    return((n :> 0) :* rowmax((J(rows(n), 1, anonymize_size), anonymize_size :* und_round_half_even(n :/ anonymize_size))))
}

real colvector und_round_half_even(real colvector v)
{
    // Halves are rounded to the even number, as R and Python do
    real colvector r
    r = round(v)
    return(r - ((v - floor(v) :== .5) :& (mod(r, 2) :== 1)))
}

void und_stage_two(string scalar frame, string scalar touse)
{
    // Called by undid_stage_two.ado, whose options are in local macros with their names. The
    // observations to use are marked by the variable touse.
    struct und_csv scalar csv
    struct und_periods scalar periods
    struct und_silo_data scalar data
    string scalar silo, date_format, treatment_time, path_trends, path_diff, implementation, covariate_text
    string colvector covariates, factors, ignored
    string rowvector names
    real colvector y, dates, treatments, period, used, own
    real matrix x
    real scalar common, anonymize, size, n_after, last_start, treated_from
    silo = strtrim(st_local("silo_name"))
    anonymize = und_flag("anonymize_weights")
    size = strtoreal(st_local("anonymize_size"))
    if (size < 1 | size >= .) und_error("anonymize_size must be a positive integer.")
    path_trends = und_output_path(st_local("filepath"), "trends_data_" + silo + ".csv")
    path_diff = und_output_path(st_local("filepath"), "filled_diff_df_" + silo + ".csv")

    // The rows of this silo in the empty_diff_df.csv
    csv = und_read_csv(st_local("empty_diff_filepath"), frame)
    common = und_check_diff_columns(csv)
    if (!anyof(und_column(csv, "silo_name"), silo)) {
        und_error("The silo_name " + silo + " is not in the empty_diff_df.csv, which has: " + und_join(und_unique(und_column(csv, "silo_name"))))
    }
    csv.values = select(csv.values, und_column(csv, "silo_name") :== silo)
    date_format = und_check_date_format(und_column(csv, "date_format")[1], "date_format in the empty_diff_df.csv")
    implementation = (und_has_column(csv, "implementation") ? und_column(csv, "implementation")[1] : "blended")

    // The covariates
    covariate_text = (und_flag("consider_covariates") ? und_column(csv, "covariates")[1] : "none")
    covariates = (covariate_text == "none" ? J(0, 1, "") : und_unique(und_tokens(subinstr(covariate_text, ";", " "))))
    factors = und_tokens(st_local("factor"))
    ignored = select(factors, und_match(factors, covariates) :== 0)
    if (rows(ignored)) {
        und_warn("The following variables in factor() are not covariates being considered and will be ignored: " + und_join(ignored))
    }
    und_drop_missing(st_local("outcome_column"), st_local("time_column"), covariates, touse)
    dates = und_time_variable(st_local("time_column"), touse, st_local("silo_date_format"))
    y = st_data(., st_local("outcome_column"), touse)
    und_covariate_columns(covariates, factors, touse, x, names)

    // Match the dates of the silo to the periods of the analysis
    if (common) treatments = und_parse_dates(und_unique(und_column(csv, "common_treatment_time")), date_format)
    else if (und_has_column(csv, "treatment_times")) {
        treatments = und_parse_dates(tokens(subinstr(und_column(csv, "treatment_times")[1], ";", " "))', date_format)
    }
    else treatments = und_parse_dates(und_unique(und_column(csv, "gvar")), date_format)
    periods = und_analysis_periods(und_parse_dates(und_column(csv, "start_time")[1], date_format),
                                   und_parse_dates(und_column(csv, "end_time")[1], date_format), und_column(csv, "freq")[1], treatments)
    last_start = max(select(periods.starts, periods.starts :<= periods.last))
    n_after = sum((dates :> periods.last) :&
                  (dates :< last_start + max(periods.starts[|2 \ .|] - periods.starts[|1 \ rows(periods.starts) - 1|])))
    if (n_after) {
        und_warn(strofreal(n_after, "%18.0g") + " observation(s) shortly after the end time (" + und_date_text(periods.last, "yyyy-mm-dd") +
                 ") are not used. If they should be, the end time in the init.csv has to be later.")
    }
    period = und_match_dates(dates, periods, treatments)
    used = und_which(period :> 0)
    if (rows(used) == 0) und_error("The silo has no observations within the periods of the analysis.")
    data = und_demean(y[used], x[used, .], period[used], rows(periods.starts))
    if (any(data.n :== 0)) {
        und_warn("No obs found for: " + und_join(und_date_text(select(periods.starts, data.n :== 0), date_format)))
    }

    // The treatment time of the silo, as the period from which it is treated
    own = common ? 1 : selectindex(und_number_column(csv, "RI") :== 0)[1]
    if (common) {
        treated_from = und_match_treatment_times(treatments[1], periods.starts)
        if (!sum(data.n :* (periods.starts :< treated_from)) | !sum(data.n :* (periods.starts :>= treated_from))) {
            und_error("The silo needs at least one observation before and one from the treatment time (" +
                      und_date_text(treated_from, date_format) + ").")
        }
    }
    else treated_from = und_parse_dates(und_column(csv, "gvar")[own], date_format)
    treatment_time = (und_number_column(csv, "treat")[own] == 1 ? und_date_text(treated_from, date_format) : "control")

    und_write_trends(path_trends, csv, data, periods.starts, silo, treatment_time, covariate_text, names, date_format,
                     implementation, common, anonymize * round(size))

    // Only the trends data are needed under common adoption or for the implementation "region"
    if (common | !strpos(implementation, "blended")) {
        und_saved("trends_data_" + silo + ".csv", path_trends)
        printf("{txt}This is the only file needed from this silo for %s. There is no filled_diff_df_%s.csv.\n",
               (common ? "common adoption" : "implementation(region)"), silo)
        return
    }
    und_write_diffs(path_diff, csv, data, periods.starts, names, date_format, anonymize * round(size))
    und_saved("filled_diff_df_" + silo + ".csv", path_diff)
    und_saved("trends_data_" + silo + ".csv", path_trends)
}

real scalar und_check_diff_columns(struct und_csv scalar csv)
{
    // Whether a diff_df is one for common adoption (1) or for staggered adoption (0)
    string rowvector shared, needed
    real scalar common, j
    shared = ("silo_name", "treat", "start_time", "end_time", "weights", "diff_estimate", "diff_var", "diff_estimate_covariates",
              "diff_var_covariates", "covariates", "date_format", "freq", "n", "n_t", "anonymize_size")
    common = und_has_column(csv, "common_treatment_time")
    needed = shared, (common ? "common_treatment_time" : ("gvar", "diff_times", "gt", "RI"))
    for (j = 1; j <= cols(needed); j++) {
        if (!und_has_column(csv, needed[j])) und_error("The CSV file is not a diff_df CSV file: it has no column " + needed[j] + ".")
    }
    if (rows(csv.values) == 0) und_error("The diff_df CSV file has no rows.")
    return(common)
}

void und_drop_missing(string scalar outcome, string scalar time, string colvector covariates, string scalar touse)
{
    // Check the variables of the silo, and leave out observations with missing values, with a
    // warning. Text with only spaces is missing as well.
    string colvector variables, absent, texts
    real colvector keep, missing, mark
    real scalar i, n
    absent = J(0, 1, "")
    for (i = 1; i <= rows(covariates); i++) if (_st_varindex(covariates[i]) >= .) absent = absent \ covariates[i]
    if (rows(absent)) {
        und_error("Could not find the covariates " + und_join(absent) + " in the local silo data. Rename the variables to match the " +
                  "empty_diff_df.csv, or set consider_covariates(0).")
    }
    if (st_isstrvar(outcome)) und_error(outcome + " must be a numeric variable.")
    variables = outcome \ time \ covariates
    mark = st_data(., touse)
    keep = selectindex(mark)
    n = rows(keep)
    missing = J(n, 1, 0)
    texts = J(0, 1, "")
    for (i = 1; i <= rows(variables); i++) {
        mark = (st_isstrvar(variables[i]) ? ustrtrim(st_sdata(keep, variables[i])) :== "" : st_data(keep, variables[i]) :>= .)
        if (any(mark)) texts = texts \ (variables[i] + " (" + strofreal(sum(mark), "%18.0g") + ")")
        missing = missing :| mark
    }
    if (!any(missing)) return
    und_warn("Found missing values in: " + und_join(texts) + ". Dropped " + strofreal(sum(missing), "%18.0g") +
             " observation(s) with missing values. " + strofreal(n - sum(missing), "%18.0g") + " observation(s) remain.")
    if (all(missing)) und_error("No observations remain after dropping those with missing values.")
    st_store(keep, touse, !missing)
}

void und_write_trends(string scalar path, struct und_csv scalar csv, struct und_silo_data scalar data, real colvector starts,
                      string scalar silo, string scalar treatment_time, string scalar covariates, string rowvector names,
                      string scalar date_format, string scalar implementation, real scalar common, real scalar anonymize_size)
{
    // The trends data: one row per period
    struct und_estimate scalar fit
    real colvector lambda, var, var_covariates, pair
    real scalar n
    n = rows(starts)
    lambda = var = var_covariates = J(n, 1, .)
    if (cols(names)) {
        fit = und_time_effects(data)
        lambda = fit.value
        if ((common | strpos(implementation, "region")) & cols(fit.collinear)) {
            und_warn_collinear(names, (strofreal(fit.collinear'), J(cols(fit.collinear), 1, "")), "region")
        }
    }

    // With two silos and two periods, the standard error of the ATT under common adoption comes
    // from the variances of the silos' differences
    pair = und_which(data.n :> 0)
    if (common & rows(pair) == 2) {
        fit = und_two_periods(data, pair[1], pair[2], 0)
        var = J(n, 1, fit.variance)
        if (cols(names)) {
            fit = und_two_periods(data, pair[1], pair[2], 1)
            var_covariates = J(n, 1, fit.variance)
        }
    }
    und_write_csv(path, ("silo_name", "treatment_time", "time", "mean_outcome", "lambda_covariates", "covariates", "date_format", "freq", "n",
                         "diff_var", "diff_var_covariates", "weights", "anonymize_size", "implementation"),
                  (J(n, 1, (silo, treatment_time)), und_date_text(starts, date_format), und_numbers((data.y_mean, lambda)),
                   J(n, 1, (covariates, date_format, und_column(csv, "freq")[1])), und_numbers((und_count(data.n, anonymize_size), var, var_covariates)),
                   J(n, 1, (und_column(csv, "weights")[1], (anonymize_size ? strofreal(anonymize_size) : "NA"), implementation))))
}

void und_write_diffs(string scalar path, struct und_csv scalar csv, struct und_silo_data scalar data, real colvector starts,
                     string rowvector names, string scalar date_format, real scalar anonymize_size)
{
    // Fill in the empty_diff_df for staggered adoption: the difference between the periods of every
    // row, without and with covariates, its variance, and its numbers of observations
    struct und_estimate scalar plain, adjusted
    string matrix dropped
    string colvector times
    string scalar weights
    string rowvector columns
    real matrix pairs, distinct, filled
    real colvector here
    real scalar i, j, pre, post
    times = und_column(csv, "diff_times")
    pairs = und_match(und_parse_dates(substr(times, strpos(times, ";") :+ 1, .), date_format), starts),
            und_match(und_parse_dates(substr(times, 1, strpos(times, ";") :- 1), date_format), starts)
    if (any(pairs :== 0)) {
        und_error("The diff_times in the empty_diff_df.csv are not periods of the analysis. Create the file again with undid_diff.")
    }
    weights = und_column(csv, "weights")[1]
    filled = J(rows(pairs), 6, .)        // the columns of the variable columns below
    dropped = J(0, 2, "")

    // Rows with the same pair of periods have the same difference
    distinct = und_unique(pairs)
    for (i = 1; i <= rows(distinct); i++) {
        pre = distinct[i, 1]
        post = distinct[i, 2]
        if (data.n[pre] == 0 | data.n[post] == 0) continue
        here = selectindex((pairs[., 1] :== pre) :& (pairs[., 2] :== post))
        plain = und_two_periods(data, pre, post, 0)
        filled[here, (1, 2)] = J(rows(here), 1, (plain.value, plain.variance))
        if (cols(names)) {
            adjusted = und_two_periods(data, pre, post, 1)
            filled[here, (3, 4)] = J(rows(here), 1, (adjusted.value, adjusted.variance))
            for (j = 1; j <= cols(adjusted.collinear); j++) dropped = dropped \ (strofreal(adjusted.collinear[j]), times[here[1]])
        }
        if (weights == "diff" | weights == "both") {
            filled[here, 5] = J(rows(here), 1, und_count(data.n[pre] + data.n[post], anonymize_size))
        }
        if (weights == "att" | weights == "both") filled[here, 6] = J(rows(here), 1, und_count(data.n[post], anonymize_size))
    }
    und_warn_collinear(names, dropped, "blended")

    columns = ("diff_estimate", "diff_var", "diff_estimate_covariates", "diff_var_covariates", "n", "n_t")
    for (j = 1; j <= cols(columns); j++) csv.values[., selectindex(csv.names :== columns[j])[1]] = und_numbers(filled[., j])
    if (anonymize_size) {
        csv.values[., selectindex(csv.names :== "anonymize_size")[1]] = J(rows(csv.values), 1, strofreal(anonymize_size))
    }
    if (!und_has_column(csv, "implementation")) {
        csv.names = csv.names, "implementation"
        csv.values = csv.values, J(rows(csv.values), 1, "blended")
    }
    und_write_csv(path, csv.names, csv.values)
}

end
