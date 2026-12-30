/*------------------------------------*/
/*undid_plot.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// The data behind the plots, from the trends data CSV files

version 16
mata:

void und_plot(string scalar data_frame, string scalar plot_frame)
{
    // Called by undid_plot.ado, whose options are in local macros with their names. Puts the data of
    // the plot into the frame plot_frame, and what else the graph needs into local macros.
    struct und_trends scalar trends
    string colvector chosen, silos, labels, unknown
    string scalar plot, folder, controls
    real colvector period, own, silo, keep, starts
    real scalar weights, groupmin, hc, ci, step, i
    plot = und_option("plot", "conditional", ("conditional", "conditional2", "event", "agg", "silo", "dis"))
    if (plot == "dis") plot = "conditional"         // (its name in earlier versions)
    st_local("plot", plot)
    controls = und_option("controls", "average", ("average", "separate"))
    weights = und_flag("weights") & plot != "conditional"         // (which has no averages)
    groupmin = strtoreal(st_local("groupmin"))
    if (groupmin < 1) und_error("groupmin must be a positive integer.")
    hc = strtoreal(st_local("hc"))
    if (!anyof((0, 1, 2, 3, 4), hc)) und_error("hc must be one of: 0, 1, 2, 3, 4.")
    ci = strtoreal(st_local("ci"))
    if (ci < 0 | ci >= 1) und_error("ci must be at least 0 and less than 1.")

    // Read the trends data of the silos
    folder = subinstr(st_local("dir_path"), "\", "/")
    while (strlen(folder) > 1 & substr(folder, -1, 1) == "/") folder = substr(folder, 1, strlen(folder) - 1)
    trends = und_read_trends(folder, und_flag("covariates"), data_frame)
    if (!trends.any_rows) und_error("No trends_data_*.csv files found in: " + folder)
    silos = und_unique(trends.silo)
    keep = J(rows(trends.silo), 1, 1)
    chosen = und_names(st_local("only"), silos)
    unknown = select(chosen, und_match(chosen, silos) :== 0)
    if (rows(unknown)) und_error("The following silos in only() do not exist in the data: " + und_join(unknown))
    if (rows(chosen)) keep = (und_match(trends.silo, chosen) :> 0)
    chosen = und_names(st_local("omit"), silos)
    unknown = select(chosen, und_match(chosen, silos) :== 0)
    if (rows(unknown)) und_error("The following silos in omit() do not exist in the data: " + und_join(unknown))
    keep = keep :& (und_match(trends.silo, chosen) :== 0)
    if (!any(keep)) und_error("No data remaining after applying only() and omit().")
    und_keep_trends(trends, keep)

    // The periods are numbered, and labelled by their first day
    starts = uniqrows(trends.time)
    labels = trends.time_text[und_match(starts, trends.time)]
    step = ceil(rows(starts) / 10)
    unknown = J(0, 1, "")
    for (i = 1; i <= rows(starts); i = i + step) unknown = unknown \ (strofreal(i) + " " + char(34) + labels[i] + char(34))
    st_local("period_labels", und_join(unknown, " "))
    st_local("period_length", trends.freq)

    // The values that can be plotted
    keep = (trends.y :< .)
    if (weights) keep = keep :& (trends.n :< .) :& (trends.n :> 0)
    if (!any(keep)) und_error("The trends data have no values to plot" + (weights ? ". Try weights(0)." : "."))
    und_keep_trends(trends, keep)
    if (!weights) trends.n = J(rows(trends.y), 1, 1)
    silos = und_unique(trends.silo)
    silo = und_match(trends.silo, silos)
    period = und_match(trends.time, starts)
    // The period from which every silo is treated: 0 for control silos, and for treated silos whose
    // treatment period is not in the data
    own = und_match(trends.treatment[und_match(silos, trends.silo)], starts)
    keep = (trends.treatment[und_match(silos, trends.silo)] :< .)

    // Only some of the treated silos
    chosen = und_names(st_local("treated_silos"), silos)
    if (rows(chosen)) {
        unknown = select(chosen, und_match(chosen, select(silos, keep)) :== 0)
        if (rows(unknown)) und_error("The following are not treated silos in the data: " + und_join(unknown))
    }
    else chosen = select(silos, keep)
    st_local("treatment_periods", und_join(strofreal(uniqrows(select(own, (own :> 0) :& (und_match(silos, chosen) :> 0))))', " "))

    if (plot == "event") und_plot_event(plot_frame, trends, silo, period, own, und_match(silos, chosen) :> 0, weights, groupmin, hc, ci)
    else if (plot == "conditional2") {
        und_plot_changes(plot_frame, trends, silos, silo, period, own, keep, chosen, und_flag("notyet"), controls == "average", rows(starts))
    }
    else und_plot_levels(plot_frame, plot, trends, silos, silo, period, keep, und_match(silos, chosen) :> 0)
}

void und_plot_data(string scalar frame, string rowvector names, real matrix values)
{
    // Put the data of the plot into the frame
    string scalar current
    current = st_framecurrent()
    st_framecurrent(frame)
    st_addobs(rows(values))
    (void) st_addvar("double", names)
    st_store(., names, values)
    st_framecurrent(current)
}

void und_plot_levels(string scalar frame, string scalar plot, struct und_trends scalar trends, string colvector silos, real colvector silo,
                     real colvector period, real colvector treated, real colvector shown)
{
    // The outcomes in levels: averages of the treated and of the control silos (agg), of the control
    // silos only (silo), or none (conditional). The lines are numbered, and the macros line_# have their names.
    real matrix values, sums
    real colvector line, keep, cell, start
    string colvector names
    real scalar i
    if (plot == "agg") {
        line = 1 :+ treated
        names = "Control Group" \ "Treatment Group"
        shown = shown :| !treated
    }
    else {
        shown = shown :| !treated
        names = silos
        if (plot == "silo") names = names :* treated + "Control Silos" :* !treated
        names = uniqrows((names, strofreal(treated)))[., 1]
        // One line for every silo: first the control silos, then the treated ones by treatment time
        if (plot == "conditional") {
            start = trends.treatment[und_match(silos, trends.silo)]
            names = silos[order((treated, start, (1::rows(silos))), (1, 2, 3))]
        }
        line = und_match((plot == "silo" ? silos :* treated + "Control Silos" :* !treated : silos), names)
    }
    keep = und_which(shown[silo])
    cell = und_codes((line[silo[keep]], period[keep]))
    sums = und_sums_by((trends.n[keep], trends.n[keep] :* trends.y[keep]), cell, max(cell))
    values = uniqrows((line[silo[keep]], period[keep])), sums[., 2] :/ sums[., 1]
    und_plot_data(frame, ("line", "x", "y"), values)
    st_local("n_lines", strofreal(rows(names)))
    for (i = 1; i <= rows(names); i++) {
        st_local("line_" + strofreal(i), names[i])
        if (plot == "conditional") st_local("start_" + strofreal(i), trends.treatment_text[und_match(names[i], trends.silo)])
        st_local("treated_" + strofreal(i), strofreal(any(select(treated, line :== i))))
    }
}

void und_plot_event(string scalar frame, struct und_trends scalar trends, real colvector silo, real colvector period, real colvector own,
                    real colvector shown, real scalar weights, real scalar groupmin, real scalar hc, real scalar ci)
{
    // The means of the treated silos by period relative to treatment, with their confidence intervals.
    // There is no interval for an estimate from fewer than groupmin silos.
    real matrix values
    real colvector event, keep, times, here, w, has_interval
    real rowvector window, estimate
    real scalar i, margin, T
    event = period - own[silo]
    keep = (own[silo] :> 0) :& shown[silo]
    window = strtoreal(tokens(st_local("event_window")))
    if (cols(window) == 2) keep = keep :& (event :>= window[1]) :& (event :<= window[2])
    if (!any(keep)) und_error("There are no treated silos to plot" + (cols(window) == 2 ? " within the event window." : "."))
    times = uniqrows(select(event, keep))
    T = rows(times)
    values = J(T, 6, .)              // event time, estimate, limits, number of silos, isolated interval
    for (i = 1; i <= T; i++) {
        here = selectindex(keep :& (event :== times[i]))
        w = (weights ? trends.n[here] : J(rows(here), 1, 1))
        estimate = und_mean_estimate(trends.y[here], w, hc, ., .)
        margin = (rows(here) >= max((groupmin, 2)) & ci > 0 ? invttail(rows(here) - 1, (1 - ci) / 2) * estimate[2] : .)
        values[i, .] = (times[i], estimate[1], estimate[1] - margin, estimate[1] + margin, rows(here), 0)
    }
    // An interval without a neighbour has no width as an area, so it is drawn as a line
    has_interval = 0 \ (values[., 3] :< .) \ 0
    values[., 6] = has_interval[|2 \ T + 1|] :& !has_interval[|1 \ T|] :& !has_interval[|3 \ T + 2|]
    und_plot_data(frame, ("x", "y", "lower", "upper", "n_silos", "isolated"), values)
    st_local("any_interval", strofreal(any(has_interval)))
}

void und_plot_changes(string scalar frame, struct und_trends scalar trends, string colvector silos, real colvector silo, real colvector period,
                      real colvector own, real colvector treated, string colvector chosen, real scalar notyet, real scalar average, real scalar T)
{
    // The changes since the period before treatment of every treated silo and of its control silos, which
    // are those of undid_stage_three: never-treated silos and, with notyet, silos that are treated later
    // than both this silo and the period
    real matrix y, n, change, w, is_control, values
    real colvector places, panels, x, mean_change, first, column
    real scalar R, i, s, g, j, n_panels, low, high
    string scalar label
    R = rows(silos)
    if (rows(uniqrows(select(own, own :> 0))) < 2) {
        und_error("plot(conditional2) is only available for staggered adoption. The ATT under common adoption is not a comparison with the " +
                  "period before treatment.")
    }
    y = n = J(T * R, 1, .)
    places = (period :- 1) :* R + silo
    y[places] = trends.y
    n[places] = trends.n
    y = colshape(y, R)
    n = colshape(n, R)
    panels = und_which((own :> 0) :& (und_match(silos, chosen) :> 0))
    panels = panels[order((own[panels], panels), (1, 2))]
    x = 1::T
    values = J(0, 5, .)              // panel, period, treated silo, control silos, treatment
    n_panels = 0
    first = J(0, 1, .)
    for (i = 1; i <= rows(panels); i++) {
        s = panels[i]
        g = own[s]
        if (g < 2) continue
        change = y :- y[g - 1, .]
        if (!any(change[., s] :< .)) continue
        n_panels++
        is_control = J(T, 1, (own :== 0)' :& !treated') :| (notyet :& (J(T, 1, own') :> rowmax((x, J(T, 1, g)))))
        w = (n :+ n[g - 1, .]) :* is_control
        values = values \ (J(T, 1, n_panels), x, change[., s], J(T, 2, .))
        if (average) {
            mean_change = und_mean_of_defined(change :/ is_control, w)
            values = values \ (J(T, 1, n_panels), x, J(T, 1, .), mean_change, J(T, 1, .))
        }
        else {
            for (j = 1; j <= R; j++) {
                column = change[., j] :/ is_control[., j]
                // A row without values keeps the lines of the silos apart
                if (any(column :< .)) values = values \ (J(T + 1, 1, n_panels), (x \ .), J(T + 1, 1, .), (column \ .), J(T + 1, 1, .))
            }
        }
        first = first \ g
        label = silos[s] + " (treated " + trends.treatment_text[und_match(silos[s], trends.silo)] + ")"
        st_local("panel_" + strofreal(n_panels), label)
    }
    if (n_panels == 0) und_error("None of the treated silos is observed in the period before its treatment.")

    // The treatment times are vertical lines from the lowest to the highest value
    low = min(values[., (3, 4)])
    high = max(values[., (3, 4)])
    for (i = 1; i <= n_panels; i++) values = values \ (J(2, 1, (i, first[i])), J(2, 2, .), (low \ high))
    und_plot_data(frame, ("panel", "x", "y_treated", "y_control", "treatment"), values)
    st_local("n_panels", strofreal(n_panels))
}

end
