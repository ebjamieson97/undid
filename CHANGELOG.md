# Changelog

## 3.0.0
Version 3.0.0 matches version 4.0.0 of the R package [undidR](https://github.com/ebjamieson97/undidR). Both give the same results, and their CSV files can be mixed.

* **Every silo needs to rerun `undid_stage_two` with this version.** The files of earlier versions do not have everything that `undid_stage_three` needs. The `init.csv` from earlier versions still works. The `empty_diff_df.csv` does too, unless the treatment times do not match the periods (see below).
* **Staggered adoption: ATTs are now averages of ATT(r,t)'s**, as in the latest version of [Karim, Webb, Austin, and Strumpf](https://arxiv.org/abs/2403.15910). ATT(r,t) is the effect on treated silo r in period t. Previously, the ATT of a treatment time or of a silo came from one regression that pooled the differences of all periods. With `notyet(1)`, that ATT could be different from zero even if treatment had no effect. Results by treatment time and by silo change, and so do many standard errors.
* **Common adoption: the ATT now comes from one regression** of the mean outcomes of every silo and period on silo and time fixed effects (Section 5.1 of the paper). Previously, it compared one pre/post difference per silo. All common adoption results change. `undid_stage_two` only writes `trends_data_silo_name.csv`, and there are no sub-aggregate ATTs.
* The options of `agg()` are now `"cohort"` (the default), `"region"`, `"simple"`, `"rgt"`, `"time"`, `"calendar"`, `"policy"`, `"policy_cohort"`, `"policy_gt"`, `"policy_time"`, and `"policy_calendar"`. The policy options are for silos with different policies and come with `treated_policies()`, `combine_policies()`, and `policy_weighting()`.
* New option `implementation()` in `undid_diff` and `undid_stage_three`, which sets how covariates enter under staggered adoption.
  * `"blended"` (the default) is what earlier versions did: every silo estimates the effects of the covariates separately for each pair of periods.
  * `"region"` is new: every silo estimates one effect per covariate from all of its periods. If only `"region"` is chosen, `undid_stage_two` only writes `trends_data_silo_name.csv`.
* The jackknife and the randomization inference now follow the paper.
  * Jackknife standard errors are centered at the mean of the leave-one-silo-out estimates. They need at least two treated and two control silos.
  * Randomization inference p-values now count the actual assignment and ties, so they can no longer be zero. They are kernel-smoothed if fewer than 99 permutations are used (option `ri_kernel_cutoff()`).
  * If there are at most `nperm()` other assignments of the treatment times, all of them are used.
  * `verbose()` now defaults to 500, and `max_attempts()` is removed, as it is no longer needed.
* Dates:
  * If a treatment time falls inside a period, observations from the treatment time on now belong to the next period, which is the first treated period.
  * Observations after the end time are not used. With daily dates and yearly periods, write the end time as `2000-12-31` rather than `2000`, which stands for January 1, 2000.
  * Silos that are treated at or before the start time are left out, and silos that are treated after the end time are used as controls, both with a warning.
* `undid_stage_two`:
  * accepts `if` and `in`, Stata date variables and years for `time_column()` (`silo_date_format()` is then not needed), and categorical covariates (string variables, or the new option `factor()`),
  * leaves out observations with missing values, with a warning, instead of stopping,
  * warns about covariates that it leaves out because they are collinear.
* `undid_plot`:
  * now draws one line for every silo by default, `plot("conditional")`, as in R and Python. The control silos are grey and share one entry of the legend. The averages of the treated and of the control silos, the default before, are `plot("agg")`. `"dis"` still works as another name for `"conditional"`,
  * has the new plot type `"conditional2"`, which shows the change of each treated silo since the period before treatment next to that of its control silos, with the options `treated_silos()`, `controls()`, and `notyet()`,
  * only draws event study confidence intervals for estimates from at least three treated silos (option `groupmin()`),
  * now uses HC1 standard errors by default, like `undid_stage_three`.
* `undid_stage_three` also returns the ATT(r,t)'s in `r(att_rt)`, the ATTs of the policies in `r(policies)`, and the settings.
* `undid_stage_three` stops if the folder has two files of the same silo, such as a file that was downloaded twice, and warns about names in `only()` and `omit()` that are not silos in the data.
* `undid_stage_three` warns about silos that are left out because only one of their two files is in the folder, and stops if the files of some silos were made with another `empty_diff_df.csv` that has other periods. Before, it gave an ATT without saying so.
* Dates can have days and months with one digit, such as 1/1/2000. The covariates in the `init.csv` can be separated by semicolons or commas.
* `undid_plot` shows fewer labels of periods if they are long, so that they do not overlap.
* Silo names can contain spaces.
* All commands are faster. With 51 silos and 12 years, stage two for all silos takes 2.3 seconds instead of 25, and stage three 0.8 seconds instead of 7.
