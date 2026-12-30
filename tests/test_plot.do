// test_plot.do: undid_plot draws every type of plot; its data are checked where it stores them

do setup.do
set graphics off

foreach plot in agg dis conditional silo event conditional2 {
    foreach covariates in 0 1 {
        undid_plot, dir_path("data/staggered") plot(`plot') covariates(`covariates')
        undid_plot, dir_path("data/staggered") plot(`plot') covariates(`covariates') weights(0)
    }
}
foreach plot in agg dis silo event {
    undid_plot, dir_path("data/common") plot(`plot')
}
undid_plot, dir_path("data/staggered") plot(event) event_window(-3 3) ci(0.9) hc(3) groupmin(1)
undid_plot, dir_path("data/staggered") plot(event) ci(0)
undid_plot, dir_path("data/staggered") plot(conditional2) treated_silos(71 58) controls(separate) notyet(1)
undid_plot, dir_path("data/staggered") plot(silo) omit(71) treated_colours(red blue) control_colours(green)

// The default has one line for each of the 12 silos
undid_plot, dir_path("data/staggered")
frame create trends
frame create points
local dir_path "data/staggered"
local covariates 0
local notyet 0
local weights 1
local groupmin 3
local hc 1
local ci .95
local plot ""
mata: und_plot("trends", "points")
assert "`plot'" == "conditional" & `n_lines' == 12
frame drop trends
frame drop points

// Errors
fails_with "only available for staggered adoption" : undid_plot, dir_path("data/common") plot(conditional2)
fails_with "are not treated silos" : undid_plot, dir_path("data/staggered") plot(conditional2) treated_silos(73)
fails_with "plot must be one of" : undid_plot, dir_path("data/staggered") plot(all)
fails_with "ci must be" : undid_plot, dir_path("data/staggered") plot(event) ci(95)
fails_with "groupmin must be" : undid_plot, dir_path("data/staggered") plot(event) groupmin(0)
fails_with "within the event window" : undid_plot, dir_path("data/staggered") plot(event) event_window(50 60)
fails_with "do not exist in the data" : undid_plot, dir_path("data/staggered") only(1)
