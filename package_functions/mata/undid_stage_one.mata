/*------------------------------------*/
/*undid_stage_one.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Stage one: the init.csv and the empty_diff_df.csv

version 16
mata:

void und_init()
{
    // Called by undid_init.ado, whose options are in local macros with their names
    string matrix init
    string colvector silos, starts, ends, treatments
    string rowvector names
    string scalar covariates, path
    real scalar n
    path = und_output_path(st_local("filepath"), st_local("filename"))
    starts = und_names(st_local("start_times"), "")
    ends = und_names(st_local("end_times"), "")
    treatments = strlower(und_names(st_local("treatment_times"), ""))
    // Text in quotes can be several silo names, or one name with spaces such as "New York". It is the
    // one that gives as many silos as treatment times.
    silos = und_names(st_local("silo_names"), "")
    if (rows(silos) != rows(treatments)) {
        if (rows(und_tokens(st_local("silo_names"))) == rows(treatments)) silos = und_tokens(st_local("silo_names"))
    }
    n = rows(silos)
    if (rows(starts) == 1) starts = J(n, 1, starts)
    if (rows(ends) == 1) ends = J(n, 1, ends)
    if (rows(treatments) != n | rows(starts) != n | rows(ends) != n) {
        und_error("silo_names and treatment_times must have the same number of entries (" + strofreal(n) + " and " +
                  strofreal(rows(treatments)) + "), and start_times and end_times either one entry or as many as silo_names.")
    }
    names = ("silo_name", "start_time", "end_time", "treatment_time")
    init = (silos, starts, ends, treatments)
    covariates = und_join(und_names(st_local("covariates"), ""), ";")
    if (covariates != "") {
        names = names, "covariates"
        init = init, J(n, 1, covariates)
    }
    und_check_init(init)
    und_write_csv(path, names, init)
    und_saved(st_local("filename"), path)
}

void und_check_init(string matrix init)
{
    // Checks of the silo names (column 1), start times, end times, and treatment times (column 4)
    string colvector repeated, treatments, dates, patterns
    if (rows(init) < 2) und_error("There must be at least two silos.")
    if (any(init[|1, 1 \ ., 4|] :== "")) und_error("There are missing values in the names or the times of the silos.")
    repeated = init[., 1]
    if (rows(und_unique(repeated)) < rows(repeated)) {
        repeated = und_unique(select(repeated, und_match(repeated, repeated) :< (1::rows(repeated))))
        und_error("The following silos are listed more than once: " + und_join(repeated))
    }
    if (rows(und_unique(init[., 2])) > 1) und_error("start_time must be the same for all silos.")
    if (rows(und_unique(init[., 3])) > 1) und_error("end_time must be the same for all silos.")
    if (!anyof(init[., 4], "control")) und_error("At least one treatment_time must be control.")
    treatments = select(init[., 4], init[., 4] :!= "control")
    if (rows(treatments) == 0) und_error("At least one treatment_time must be a date instead of control.")

    repeated = select(init[., 1], strpos(init[., 1], "/") :| strpos(init[., 1], "\"))
    if (rows(repeated)) {
        und_error("The following silo names have a slash: " + und_join(repeated) + ". The names are used as file names, so they cannot " +
                  "contain / or \.")
    }

    // Dates in the same format have the same separators. Days and months can have one or two digits, such as 1/1/2000.
    dates = init[1, 2] \ init[1, 3] \ treatments
    patterns = ustrregexra(ustrregexra(dates, "(?<![0-9])[0-9]{1,2}(?![0-9])", "0"), "[0-9]", "0")
    if (rows(und_unique(ustrregexra(patterns, "[A-Za-z]", "a"))) > 1) {
        und_error("All dates must be written in the same date format.")
    }
}

string scalar und_freq_text(string scalar freq, real scalar multiplier)
{
    // The length of a period as it is written in the CSV files, such as "1 year" or "2 years"
    string rowvector given, units
    real scalar i
    given = ("year", "years", "yearly", "annual", "annually", "month", "months", "monthly", "week", "weeks", "weekly", "day", "days", "daily")
    units = ("year", "year", "year", "year", "year", "month", "month", "month", "week", "week", "week", "day", "day", "day")
    if (!anyof(given, strlower(strtrim(freq)))) und_error("freq must be one of: year, month, week, day.")
    if (multiplier < 1 | multiplier >= .) und_error("freq_multiplier must be a positive integer.")
    i = selectindex(given :== strlower(strtrim(freq)))[1]
    return(strofreal(multiplier) + " " + units[i] + (multiplier > 1 ? "s" : ""))
}

string scalar und_implementation(string scalar text)
{
    // The option implementation() as it is written in the CSV files: blended, region, or both of
    // them separated by a semicolon
    string colvector chosen
    chosen = und_unique(und_tokens(subinstr(strlower(text), ";", " ")))
    if (rows(chosen) == 0) return("blended")
    if (rows(chosen) == 1) if (chosen == "both" | chosen == "all") return("blended;region")
    if (any((chosen :!= "blended") :& (chosen :!= "region"))) und_error("implementation must be blended, region, or both.")
    return(und_join(chosen, ";"))
}

string scalar und_covariate_list(string scalar text)
{
    // The covariates in an init.csv, which can be separated by semicolons or by commas, as "a;b"
    string colvector names
    names = strtrim(tokens(strpos(text, ";") ? text : subinstr(text, ",", ";"), ";")')
    return(und_join(select(names, (names :!= ";") :& (names :!= "")), ";"))
}

void und_diff(string scalar frame)
{
    // Called by undid_diff.ado, whose options are in local macros with their names
    struct und_csv scalar csv
    struct und_periods scalar periods
    string matrix init, values
    string colvector silos
    string rowvector names
    string scalar path, date_format, freq, weights, implementation, covariates
    real colvector treatment, gvar, keep, later, cohorts
    real scalar start, last, n, common
    path = und_output_path(st_local("filepath"), st_local("filename"))
    weights = und_option("weights", "both", ("none", "diff", "att", "both"))
    implementation = und_implementation(st_local("implementation"))
    date_format = und_check_date_format(st_local("date_format"), "date_format")
    freq = und_freq_text(st_local("freq"), strtoreal(st_local("freq_multiplier")))

    // The init.csv
    csv = und_read_csv(st_local("init_filepath"), frame)
    names = ("silo_name", "start_time", "end_time", "treatment_time")
    if (!und_has_column(csv, names[1]) | !und_has_column(csv, names[2]) | !und_has_column(csv, names[3]) | !und_has_column(csv, names[4])) {
        und_error("The init_filepath must be a CSV file with the columns " + und_join(names) + ".")
    }
    init = (und_column(csv, names[1]), und_column(csv, names[2]), und_column(csv, names[3]), strlower(und_column(csv, names[4])))
    und_check_init(init)
    start = und_parse_dates(init[1, 2], date_format)
    last = und_parse_dates(init[1, 3], date_format)
    if (start >= last) und_error("The start time must be earlier than the end time.")
    silos = init[., 1]
    treatment = J(rows(silos), 1, .)
    keep = und_which(init[., 4] :!= "control")
    treatment[keep] = und_parse_dates(init[keep, 4], date_format)

    // As in the didint packages, silos that are treated from the start are left out, and silos that
    // are treated after the end are controls
    keep = und_which(treatment :<= start)
    if (rows(keep)) {
        und_warn("The following silos are treated at or before the start time (" + init[1, 2] + "), so they have no period before " +
                 "treatment and cannot serve as controls. They are left out: " + und_join(silos[keep]))
        keep = und_which(treatment :> start)
        silos = silos[keep]
        treatment = treatment[keep]
    }
    later = und_which((treatment :> last) :& (treatment :< .))
    if (rows(later)) {
        und_warn("The following silos are treated after the end time (" + init[1, 3] + "), so they are used as controls: " +
                 und_join(silos[later]))
        treatment[later] = J(rows(later), 1, .)
    }
    if (!any(treatment :< .)) und_error("No silo is treated between the start time and the end time.")

    // The periods, and the period from which every silo is treated
    periods = und_analysis_periods(start, last, freq, select(treatment, treatment :< .))
    gvar = und_match_treatment_times(treatment, periods.starts)
    und_warn_shared_period(silos, treatment, gvar)
    cohorts = uniqrows(select(gvar, gvar :< .))
    common = (rows(cohorts) == 1)

    // The rows. The columns that the silos fill in are missing.
    covariates = und_join(und_names(st_local("covariates"), ""), ";")
    if (covariates == "" & und_has_column(csv, "covariates")) covariates = und_covariate_list(und_column(csv, "covariates")[1])
    if (covariates == "") covariates = "none"
    if (common) {
        n = rows(silos)
        names = ("silo_name", "treat", "common_treatment_time")
        values = (silos, strofreal(treatment :< .), J(n, 1, und_date_text(min(treatment), date_format)))
    }
    else {
        names = ("silo_name", "gvar", "treat", "diff_times", "gt", "RI")
        values = und_staggered_rows(silos, gvar, cohorts, periods.starts, date_format)
        n = rows(values)
    }
    names = names, ("start_time", "end_time", "weights", "diff_estimate", "diff_var", "diff_estimate_covariates", "diff_var_covariates",
                    "covariates", "date_format", "freq", "n", "n_t", "anonymize_size")
    values = values, J(n, 1, (und_date_text((start, last), date_format), weights, "NA", "NA", "NA", "NA", covariates, date_format, freq,
                              "NA", "NA", "NA"))
    if (!common) {
        names = names, "treatment_times"
        values = values, J(n, 1, und_join(und_date_text(uniqrows(select(treatment, treatment :< .)), date_format), ";"))
    }
    und_write_csv(path, (names, "implementation"), (values, J(n, 1, implementation)))
    und_saved(st_local("filename"), path)
}

void und_warn_shared_period(string colvector silos, real colvector treatment, real colvector gvar)
{
    // Warn if two silos are treated at different times within the same period
    real colvector later
    real scalar i
    later = J(rows(silos), 1, 0)
    for (i = 1; i <= rows(silos); i++) {
        if (gvar[i] < .) later[i] = (treatment[i] > min(select(treatment, gvar :== gvar[i])))
    }
    if (any(later)) {
        und_warn("THE ESTIMATES MAY BE BIASED: the following silos are treated later than another silo within the same period, so " +
                 "their observations from between the two treatment times count as treated: " + und_join(select(silos, later)) +
                 ". Use a shorter period length (freq) that keeps these treatment times apart.")
    }
}

string matrix und_staggered_rows(string colvector silos, real colvector gvar, real colvector cohorts, real colvector starts,
                                 string scalar date_format)
{
    // Under staggered adoption, every silo needs the change in its outcome between every period t
    // from a treatment time g on and the period before g. The rows with RI = 1 are differences of
    // treated silos for the treatment times of other silos. They are used for the randomization
    // inference and, with notyet, for the silo's part as a control.
    // Columns: silo_name, gvar, treat, diff_times, gt, RI
    real matrix cells, rows_own, rows_other
    real colvector mine
    real scalar i, k, g
    string matrix text
    cells = J(0, 3, .)                       // g, t, and the period before g
    for (i = 1; i <= rows(cohorts); i++) {
        g = selectindex(starts :== cohorts[i])
        cells = cells \ (J(rows(starts) - g + 1, 1, cohorts[i]), starts[|g \ .|], J(rows(starts) - g + 1, 1, starts[g - 1]))
    }
    rows_own = rows_other = J(0, 6, .)       // silo, g, treat, RI, t, period before g
    for (i = 1; i <= rows(silos); i++) {
        for (k = 1; k <= 2; k++) {
            mine = (gvar[i] >= . ? J(rows(cells), 1, k == 1) : (k == 1 ? cells[., 1] :== gvar[i] : cells[., 1] :!= gvar[i]))
            if (!any(mine)) continue
            mine = selectindex(mine)
            if (k == 1) rows_own = rows_own \ (J(rows(mine), 1, i), cells[mine, 1], J(rows(mine), 1, (gvar[i] < ., 0)), cells[mine, (2, 3)])
            else rows_other = rows_other \ (J(rows(mine), 1, i), cells[mine, 1], J(rows(mine), 1, (-1, 1)), cells[mine, (2, 3)])
        }
    }
    rows_own = sort(rows_own, (2, 1, 5)) \ rows_other
    text = und_date_text(rows_own[., (2, 5, 6)], date_format)
    return((silos[rows_own[., 1]], text[., 1], strofreal(rows_own[., 3]), text[., 2] :+ ";" :+ text[., 3],
            text[., 1] :+ ";" :+ text[., 2], strofreal(rows_own[., 4])))
}

end
