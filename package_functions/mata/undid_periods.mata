/*------------------------------------*/
/*undid_periods.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Dates as text, the periods of the analysis, and which period every date belongs to.
//
// The periods start at the start time and follow each other in steps of freq. A treatment time
// belongs to the first period that starts at or after it. An observation belongs to the last period
// that starts at or before its date, unless a treatment time falls between the start of that period
// and its date: it then belongs to the next period. No period therefore mixes observations from
// before and after a treatment time. These are the rules of the didint packages, so that both give
// the same periods.

version 16
mata:

string rowvector und_date_formats()
{
    return(("ddmonyyyy", "yyyym00", "yyyy/mm/dd", "yyyy-mm-dd", "yyyymmdd", "yyyy/dd/mm", "yyyy-dd-mm", "yyyyddmm",
            "dd/mm/yyyy", "dd-mm-yyyy", "ddmmyyyy", "mm/dd/yyyy", "mm-dd-yyyy", "mmddyyyy", "mm/yyyy", "mm-yyyy", "mmyyyy", "yyyy"))
}

string scalar und_check_date_format(string scalar date_format, string scalar name)
{
    string scalar format
    format = strlower(strtrim(date_format))
    if (!anyof(und_date_formats(), format)) {
        und_error("The " + name + " (" + date_format + ") is not recognized. It must be one of: " + und_join(und_date_formats()) + ".")
    }
    return(format)
}

real colvector und_parse_dates(string colvector text, string scalar date_format)
{
    // Text in this date format as daily dates. Text that is not a date is an error.
    string colvector s
    real colvector y, m, d, dates, bad
    string scalar pattern
    string rowvector months
    real scalar i
    s = strlower(strtrim(text))
    if (rows(s) == 0) return(J(0, 1, .))
    d = J(rows(s), 1, 1)
    // Days and months can have one digit, such as 1/1/2000 or 1jan2000
    if (strpos(date_format, "/") | strpos(date_format, "-") | date_format == "ddmonyyyy") {
        s = ustrregexra(s, "(?<![0-9])([0-9])(?![0-9])", "0$1")
    }
    if (date_format == "yyyy") {
        y = strtoreal(s) :/ (strlen(s) :== 4)
        m = d
    }
    else if (date_format == "yyyym00") {
        y = strtoreal(substr(s, 1, 4)) :/ (substr(s, 5, 1) :== "m")
        m = strtoreal(substr(s, 6, .))
    }
    else if (date_format == "ddmonyyyy") {
        months = ("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
        d = strtoreal(substr(s, 1, 2))
        m = J(rows(s), 1, 0)
        for (i = 1; i <= 12; i++) m = m + i :* (substr(s, 3, 3) :== months[i])
        y = strtoreal(substr(s, 6, .)) :/ (strlen(s) :== 9)
    }
    else {
        // The places of the year, month and day are those of the letters in the format
        pattern = date_format
        y = strtoreal(substr(s, strpos(pattern, "yyyy"), 4)) :/
            ((strlen(s) :== strlen(pattern)) :& (ustrregexra(s, "[0-9]", "") :== subinstr(subinstr(subinstr(pattern, "y", ""), "m", ""), "d", "")))
        m = strtoreal(substr(s, strpos(pattern, "mm"), 2))
        if (strpos(pattern, "dd")) d = strtoreal(substr(s, strpos(pattern, "dd"), 2))
    }
    dates = mdy(m, d, y)
    bad = und_which(dates :>= .)
    if (rows(bad)) und_error("The date " + text[bad[1]] + " does not match the date format " + date_format + ".")
    return(dates)
}

string matrix und_date_text(real matrix dates, string scalar date_format)
{
    // Daily dates as text in this date format
    string matrix y, m, d, text
    string rowvector months
    real scalar i, j
    y = strofreal(year(dates), "%04.0f")
    if (date_format == "yyyy") return(y)
    if (date_format == "yyyym00") return(y :+ "m" :+ strofreal(month(dates)))
    m = strofreal(month(dates), "%02.0f")
    d = strofreal(day(dates), "%02.0f")
    if (date_format == "ddmonyyyy") {
        months = ("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
        text = m
        for (i = 1; i <= rows(m); i++) for (j = 1; j <= cols(m); j++) text[i, j] = months[month(dates[i, j])]
        return(d :+ text :+ y)
    }
    text = J(rows(dates), cols(dates), date_format)
    return(subinstr(subinstr(subinstr(text, "yyyy", y), "mm", m), "dd", d))
}

// ---------------------------------------------------------------------------------------- //
// -------------------------------------- The periods -------------------------------------- //
// ---------------------------------------------------------------------------------------- //

struct und_periods {
    real colvector starts         // first day of every period
    real scalar last              // the end time: later observations are not used
}

real matrix und_is_month_end(real matrix dates)
{
    return(day(dates :+ 1) :== 1)
}

real colvector und_period_grid(real scalar start, real scalar value, string scalar unit, real scalar last, real scalar month_ends)
{
    // Dates from start to last in steps of value units. A step of months or years that lands on a
    // day that the month does not have goes to its last day. With month_ends, it always goes to
    // the last day of the month.
    real scalar step
    real colvector months, grid
    if (unit == "day" | unit == "week") {
        step = value * (unit == "week" ? 7 : 1)
        return(start :+ step :* (0::floor((last - start) / step)))
    }
    step = value * (unit == "year" ? 12 : 1)
    months = mofd(start) :+ step :* (0::floor((mofd(last) - mofd(start)) / step))
    grid = dofm(months) :+ rowmin((J(rows(months), 1, (month_ends ? 31 : day(start))), dofm(months :+ 1) - dofm(months))) :- 1
    return(select(grid, grid :<= last))
}

struct und_periods scalar und_analysis_periods(real scalar start, real scalar last, string scalar freq, real colvector treatment_times)
{
    // The periods from start to last, with freq as in "2 years". A treatment time after the start
    // of the last period adds one more period, for the observations from the treatment time on.
    struct und_periods scalar periods
    real colvector grid
    real scalar value, n, longest
    string scalar unit
    value = strtoreal(tokens(freq)[1])
    unit = tokens(freq)[2]
    if (substr(unit, -1, 1) == "s") unit = substr(unit, 1, strlen(unit) - 1)
    longest = value * (unit == "day" ? 1 : (unit == "week" ? 7 : (unit == "month" ? 31 : 366)))
    grid = und_period_grid(start, value, unit, last + longest, all(und_is_month_end(start \ last \ treatment_times)))
    n = sum(grid :<= last)
    if (n < 2) {
        und_error("There is only one period of " + strofreal(value) + " " + unit + (value > 1 ? "s" : "") + " between " +
                  und_date_text(start, "yyyy-mm-dd") + " and " + und_date_text(last, "yyyy-mm-dd") + ".")
    }
    periods.starts = grid[|1 \ n + any(treatment_times :> grid[n])|]
    periods.last = last
    return(periods)
}

real colvector und_match_treatment_times(real colvector treatment_times, real colvector starts)
{
    // The first day of the period that every treatment time belongs to (missing for control silos)
    real colvector matched
    real scalar i
    matched = J(rows(treatment_times), 1, .)
    for (i = 1; i <= rows(matched); i++) {
        if (treatment_times[i] < .) matched[i] = starts[sum(starts :< treatment_times[i]) + 1]
    }
    return(matched)
}

real colvector und_match_dates(real colvector dates, struct und_periods scalar periods, real colvector treatment_times)
{
    // The number of the period that every date belongs to, or 0 for dates before the first period or
    // after the end time
    real colvector distinct, position, starts, between
    real scalar i, p
    starts = periods.starts
    distinct = uniqrows(dates)
    position = J(rows(distinct), 1, 0)
    for (i = 1; i <= rows(distinct); i++) {
        p = sum(starts :<= distinct[i])
        if (p > 0 & p < rows(starts)) {
            between = select(treatment_times, (treatment_times :> starts[p]) :& (treatment_times :< starts[p + 1]))
            if (rows(between)) p = p + (distinct[i] >= min(between))
        }
        position[i] = (distinct[i] > periods.last ? 0 : p)
    }
    return(position[und_match(dates, distinct), 1])
}

end
