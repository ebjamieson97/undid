/*------------------------------------*/
/*undid_plot*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/
cap program drop undid_plot
program define undid_plot
    version 16
    syntax, dir_path(string) ///
            [plot(string) weights(int 1) covariates(int 0) omit(string asis) only(string asis) ///
            treated_colours(string) control_colours(string) ci(real 0.95) event_window(numlist min=2 max=2) hc(int 1) ///
            treated_silos(string asis) notyet(int 0) controls(string) groupmin(int 3)]

    // The data of the plot are prepared in undid_plot.mata, which also sets the local macros that
    // are used below
    _undid_mata
    tempname data points
    local current_frame = c(frame)
    nobreak {
        quietly frame create `data'
        quietly frame create `points'
        capture noisily break {
            mata: und_start(); und_plot("`data'", "`points'")
            quietly frame change `points'

            // What all plots have in common
            local outcome "Outcome Variable"
            if `covariates' local outcome "Outcome Variable (Covariate-Adjusted)"
            local grid "grid glcolor(gs14) glwidth(vthin)"
            local look "graphregion(color(white) lcolor(black)) plotregion(lcolor(black) lwidth(thin)) scheme(s1mono)"
            local legend_look "size(small) region(lcolor(none) fcolor(none))"
            local treatment_lines ""
            if "`treatment_periods'" != "" {
                local treatment_lines "xline(`treatment_periods', lcolor(gs10) lpattern(dash) lwidth(thin))"
            }

            // ------------------------------------------------------------------------------------ //
            // ------------------------- Parallel trends plots of the outcomes -------------------- //
            // ------------------------------------------------------------------------------------ //

            if inlist("`plot'", "agg", "conditional", "silo") {
                if "`treated_colours'" == "" {
                    local treated_colours "cranberry maroon red orange_red dkorange sienna brown gold pink magenta purple"
                }
                // With a line for every silo, the control silos are grey and share one entry of the legend
                local grey = ("`plot'" == "conditional" & "`control_colours'" == "")
                if "`control_colours'" == "" {
                    local control_colours "navy dknavy blue midblue ltblue teal dkgreen emerald forest_green mint cyan"
                }
                if "`plot'" == "agg" local subtitle "Plot Type: Aggregated"
                if "`plot'" == "conditional" local subtitle "Plot Type: Conditional"
                if "`plot'" == "silo" local subtitle "Plot Type: Silo"

                local lines ""
                local legend_order ""
                local n_treated = 0
                local n_control = 0
                local plotted = 0
                forvalues i = 1/`n_lines' {
                    quietly count if line == `i'
                    if r(N) == 0 continue
                    if `treated_`i'' {
                        local colour : word `= mod(`n_treated', `: word count `treated_colours'') + 1' of `treated_colours'
                        local ++n_treated
                        local symbol "triangle"
                        local suffix " (T)"
                    }
                    else {
                        local colour : word `= mod(`n_control', `: word count `control_colours'') + 1' of `control_colours'
                        local ++n_control
                        local symbol "square"
                        local suffix " (C)"
                    }
                    if "`plot'" == "agg" local suffix ""
                    if "`plot'" == "conditional" & `treated_`i'' local suffix " (`start_`i'')"
                    local width "medthick"
                    if `grey' & !`treated_`i'' {
                        local colour "gs12"
                        local width "thin"
                    }
                    local lines `"`lines' (connected y x if line == `i', lwidth(`width') lpattern(solid) lcolor(`colour') mcolor(`colour') msize(small) msymbol(`symbol'))"'
                    local ++plotted
                    if !(`grey' & !`treated_`i'') local legend_order `"`legend_order' `plotted' "`line_`i''`suffix'""'
                    else if `n_control' == 1 local legend_order `"`legend_order' `plotted' "Control silos""'
                }
                local n_entries = `plotted'
                if `grey' local n_entries = `n_treated' + (`n_control' > 0)
                local ncols = min(5, max(2, ceil(`n_entries' / 3)))
                twoway `lines', `treatment_lines' ///
                       xlabel(`period_labels', `grid') ylabel(, `grid') ///
                       legend(order(`legend_order') position(6) ring(1) cols(`ncols') `legend_look') ///
                       xtitle("Time", size(medsmall)) ytitle("`outcome'", size(medsmall)) ///
                       title("Parallel Trends Plot", size(medium) color(black)) subtitle("`subtitle'", size(small)) `look'
            }

            // ------------------------------------------------------------------------------------ //
            // ------------ Parallel trends as changes since the period before treatment ---------- //
            // ------------------------------------------------------------------------------------ //

            else if "`plot'" == "conditional2" {
                forvalues i = 1/`n_panels' {
                    label define panels `i' `"`panel_`i''"', add
                }
                label values panel panels
                local control_label "Average of the control silos"
                if "`controls'" == "separate" local control_label "Control silos"
                twoway (line y_control x if y_treated >= . & treatment >= ., cmissing(n) lcolor(gs8) lpattern(solid) lwidth(medium)) ///
                       (line y_treated x if y_treated < ., lcolor(navy) lwidth(medthick)) ///
                       (line treatment x if treatment < ., lcolor(cranberry) lpattern(shortdash) lwidth(thin)), ///
                       by(panel, title("Parallel Trends: Changes Since the Period Before Treatment", size(medium) color(black)) note("") ///
                          legend(position(6)) graphregion(color(white))) ///
                       xlabel(`period_labels', `grid' labsize(small)) ylabel(, `grid' labsize(small)) ///
                       legend(order(2 "Treated silo" 1 "`control_label'") cols(2) `legend_look') ///
                       xtitle("Time", size(medsmall)) ytitle("Change in `outcome'", size(medsmall)) `look'
            }

            // ------------------------------------------------------------------------------------ //
            // ----------------------------------- Event study plot ------------------------------- //
            // ------------------------------------------------------------------------------------ //

            else {
                local interval ""
                local isolated ""
                local legend_order `"1 "Point Estimate""'
                local subtitle "Plot Type: Event Study"
                if `any_interval' {
                    local percent = strofreal(`ci' * 100)
                    local interval "(rarea upper lower x, cmissing(n) color(ltblue%60) lwidth(none)) (rcap upper lower x if isolated, lcolor(ltblue))"
                    local legend_order `"3 "Point Estimate" 1 "`percent'% CI""'
                    local subtitle "Plot Type: Event Study with `percent'% Confidence Intervals"
                }
                twoway `interval' (connected y x, lcolor(navy) lwidth(medthick) lpattern(solid) mcolor(navy) msize(small) msymbol(circle)), ///
                       xline(0, lcolor(gs10) lpattern(dash) lwidth(thin)) yline(0, lcolor(black) lpattern(solid) lwidth(thin)) ///
                       xlabel(, `grid') ylabel(, `grid') ///
                       legend(on order(`legend_order') position(6) ring(1) cols(2) `legend_look') ///
                       xtitle("Time Since Event (Period Length: `period_length')", size(medsmall)) ///
                       ytitle("`outcome'", size(medsmall)) ///
                       title("Event Study Plot", size(medium) color(black)) subtitle("`subtitle'", size(small)) `look'
            }
        }
        local rc = _rc
        quietly frame change `current_frame'
        capture frame drop `data'
        capture frame drop `points'
    }
    if `rc' exit `rc'
end

/*--------------------------------------*/
/* Change Log */
/*--------------------------------------*/
*3.0.0 - the default is now plot("conditional") with a line for every silo (previously "agg"); "dis" is another name for it. Added plot("conditional2") with the changes since the period before treatment, and the options treated_silos, notyet, controls and groupmin. The covariates option uses lambda_covariates. Confidence intervals of event studies need at least 3 silos by default, and hc defaults to 1 as in undid_stage_three
*2.0.1 - made the HCCME computation more efficient
*2.0.0 - changed the args include_silos and omit_silos to only and omit, respectively, to better align with the undid_stage_three Stata function (as well as the R package). Also added hc arg.
*1.1.0 - now shows which silo-year combinations have missing values of mean_outcome or mean_outcome_residualized before dropping them
*1.0.0 - created function
