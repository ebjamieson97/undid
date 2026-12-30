# undid
A framework for estimating difference-in-differences with unpoolable data, based on [Karim, Webb, Austin, and Strumpf (2026)](https://arxiv.org/abs/2403.15910). Supports common or staggered adoption, multiple groups, and the inclusion of covariates. Also computes p-values for the aggregate average treatment effect on the treated via the randomization inference procedure described in [MacKinnon and Webb (2020)](https://doi.org/10.1016/j.jeconom.2020.04.024).

![undid schematic](./images/undid_schematic.png)

View the poster from the 2025 Canadian Stata Conference [here!](./images/undid_stata_presentation.pdf)

## Installation
```stata
ssc install undid
```

### Update
```stata
ssc install undid, replace
```

## Requirements
* **Stata**: Version 16 or later

## Version 3.0.0
Version 3.0.0 computes ATTs as in the latest version of the paper, so results change. **Every silo needs to rerun `undid_stage_two`.** See the [changelog](./CHANGELOG.md).

The CSV files are the same as those of the R package [undidR](https://github.com/ebjamieson97/undidR) (version 4.0.0 or later). For example, one silo can use Stata and another one R.

## Stage One: Initialize

#### 1. `undid_init` - Creates an initial CSV file (`init.csv`) and displays its filepath

Generates an initial CSV file (`init.csv`) specifying the silo names, start times, end times, and treatment times. This file is then used to create the `empty_diff_df.csv`, which is to be sent to each silo.

Control silos should be marked with `"control"` in the `treatment_times` argument.

Covariates may be specified when calling `undid_init` or when calling `undid_diff`.

Ensure that dates are all entered in the same date format, a list of compatible date formats can be seen [here.](#compatible-date-formats)

**Parameters:**

- **silo_names** (*string*):  
  A string specifying the different silo names. Silo names should be separated by spaces, e.g. `silo_names("Ontario Quebec")`. Put names that contain spaces in quotes, e.g. `silo_names("Nova Scotia" "Quebec")`.
  
- **start_times** (*string*):  
  A string which indicates the starting time for the analysis at each silo.

- **end_times** (*string*):  
  A string which indicates the end time for the analysis at each silo.

- **treatment_times** (*string*):  
  A string which indicates the treatment time at each silo. Control silos should be labelled with the treatment time `"control"`.

- **covariates** (*string, optional*):  
  A string specifying covariates to be considered at each silo.

- **filename** (*string, optional*):  
  A string specifying the outputted filename. Must end in `.csv`. Defaults to `"init.csv"`.

- **filepath** (*string, optional*):  
  A string specifying the path to the folder in which to save the output file. e.g. `` "`c(pwd)'" ``. Defaults to `` "`c(tempdir)'" ``
```stata
* For the case of many silos, as is shown here, it may be practical to create the initial 
* CSV file in Excel, Sheets, or any other similar program.

undid_init , ///
    silo_names("71 58 64 59 85 57 72" ///
               " 61 34 88" ///
               " 11 12 13 14 15 16 21" ///
               " 22 23 31 32 33 35 41" ///
               " 42 43 44 45 46 47" ///
               " 51 52 53 54 55 56 62" ///
               " 63 73 74 81 82 83 84" ///
               " 86 87 91 92 93 94 95") ///
    start_times("1989") ///
    end_times("2000") /// match treatment times to appropriate silos in the same order 
    treatment_times("1991 1993 1996 1997 1997 1998 1998" ///
                    " 1999 2000 2000" ///
                    " control control control control control control control" ///
                    " control control control control control control control" ///
                    " control control control control control control" ///
                    " control control control control control control control" ///
                    " control control control control control control control" ///
                    " control control control control control control control") ///
    covariates("asian black male") ///
				   filepath("`c(pwd)'")

init.csv saved to: C:\Users\Eric Bruce Jamieson\Documents\My Cool undid Files\init.csv
```

#### 2. `undid_diff` - Creates the CSV file to be sent out to each silo (`empty_diff_df.csv`) and displays its filepath

Creates the `empty_diff_df.csv` which lists all of the differences that need to calculated at each silo in order to compute the aggregate ATT. The `empty_diff_df.csv` is then to be sent out to each silo to be filled out.

If a treatment time falls inside a period, observations from the treatment time on belong to the next period. For example, with yearly periods from January 1 and a treatment on July 1, 2005, the first treated period is 2006 and includes the second half of 2005. Observations after the end time are not used. With daily dates and yearly periods, write the end time as `2000-12-31` rather than `2000`, which stands for January 1, 2000.

**Parameters:**

- **init_filepath** (*string*):  
  A string specifying the filepath to the `init.csv`.
  
- **date_format** (*string*):  
  A string which specifies the [date format](#compatible-date-formats) used in the `init.csv`. 

- **freq** (*string*):  
  A string which indicates the length of the time periods to be used when computing the differences in mean outcomes between periods at each silo and the length of a period for the trends data. Options are:
  - `year month week day years months weeks days`

- **covariates** (*string, optional*):  
  A string specifying covariates to be considered at each silo. If left blank uses the covariates in the column `covariates` of the `init.csv`, separated by semicolons.

- **freq_multiplier** (*integer, optional*):  
  Specify if the frequency should be multiplied by a non-zero integer. For example, if the time periods to consider are two years, set `freq("years") freq_multiplier(2)`.

- **weights** (*string, optional*):
  A string indicating the type of weighting to use. Defaults to "both". Options are:
  - "none", "diff", "att", or "both". The various options describe the level at which weights are applied (to the contrasts/differences, to the sub-aggregate ATTs, to both, or to none).

- **implementation** (*string, optional*):  
  Sets how the covariates enter under staggered adoption: `"blended"` (the default), `"region"`, or `"both"`. 
  - `"blended"`: each silo estimates the effects of the covariates separately for every pair of periods.
  - `"region"`: each silo estimates one effect per covariate from all of its periods. The results are the same as those of `ccc("region")` in the [didint](https://github.com/ebjamieson97/didint) package.
  - `"both"`: each silo computes both, and the choice is made in stage three.

  Without covariates, and under common adoption, all of them give the same results.

- **filename** (*string, optional*):  
  A string specifying the outputted filename. Must end in `.csv`. Defaults to `"empty_diff_df.csv"`.

- **filepath** (*string, optional*):  
  A string specifying the path to the folder in which to save the output file, e.g. `` "`c(pwd)'" ``. Defaults to `` "`c(tempdir)'" ``.
```stata
undid_diff, init_filepath("C:/Users/Eric Bruce Jamieson/Documents/My Cool undid Files/init.csv") date_format("yyyy") freq("year")

empty_diff_df.csv saved to: C:\Users\Eric Bruce Jamieson\Documents\My Cool undid Files\empty_diff_df.csv
```


## Stage Two: Silos

#### 3. `undid_stage_two` - Creates two CSV files (filled_diff_df_silo_name.csv and trends_data_silo_name.csv) and displays their filepaths

Based on the information given in the `empty_diff_df.csv`, computes the appropriate differences in mean outcomes at the local silo and saves as `filled_diff_df_silo_name.csv`. The mean outcomes of every period are saved as `trends_data_silo_name.csv`.

Under common adoption, and with `implementation("region")`, only `trends_data_silo_name.csv` is created. It is all that stage three needs.

Observations with missing values are left out, with a warning.

Further, covariates at the local silo should be renamed to match the spelling used in the `empty_diff_df.csv`. 

Ensure that the local silo data is loaded as Stata's active dataset before running `undid_stage_two`. 

**Parameters:**

- **empty_diff_filepath** (*string*):  
  A string specifying the filepath to the `empty_diff_df.csv`.
  
- **silo_name** (*string*):  
  A string which specifies the local silo's name as it is written in the `empty_diff_df.csv`. 

- **time_column** (*varname*):  
  A string which indicates the name of the variable in the local silo data which contains the date information. Either a string variable, a Stata date variable (e.g. with format `%td` or `%tm`), or a numeric variable with years.

- **outcome_column** (*varname*):  
  A string specifying the name of the variable in the local silo data which contains the outcome of interest.

- **silo_date_format** (*string, optional*):  
  A string specifying the [date format](#compatible-date-formats) used in the `time_column` variable. Only needed if `time_column` is a string variable.
  
- **consider_covariates** (*int, optional*):  
  An integer which if set to 0 (false) ignores computations involving the covariates specified in the `empty_diff_df.csv`. Defaults to 1 (true).

- **factor** (*varlist, optional*):  
  Covariates whose numbers stand for categories, e.g. `factor(educ)`. They are turned into dummy variables. String covariates always are.

- **filepath** (*string, optional*):  
  A string specifying the path to the folder in which to save the output file, e.g. `` "`c(pwd)'" ``. Defaults to `` "`c(tempdir)'" ``.

- **anonymize_weights** (*int, optional*):
  An integer which if set to 1 (true) will round all the counts of observations (n) and counts of post-treatment observations (n_t)
  associated with each contrast to the nearest multiple of **anonymize_size**. Defaults to 0 (false). 

- **anonymize_size** (*int, optional*):
  An integer which defines to the value to be rounded to should **anonymize_weights** be toggled on. Defaults to 5. 
```stata
* An analogous script would be run at each silo 
use "test_dta_files\State71.dta", clear
undid_stage_two, empty_diff_filepath("data\staggered\empty_diff_df.csv") silo_name("71") time_column(year) outcome_column(coll) filepath("`c(pwd)'")

filled_diff_df_71.csv saved to: C:\Users\User\Current Folder\filled_diff_df_71.csv
trends_data_71.csv saved to: C:\Users\User\Current Folder\trends_data_71.csv
```

## Stage Three: Analysis

#### 4. `undid_stage_three` - Computes and displays UNDID results (aggregate ATT, standard errors, p-values)

Takes in all of the `filled_diff_df_silo_name.csv`'s and `trends_data_silo_name.csv`'s and uses them to compute the aggregate ATT and the sub-aggregate ATTs, with their standard errors and p-values.

**Staggered adoption.** For every treated silo r and every period t from its treatment on, ATT(r,t) is the change in the silo's outcome since the period before treatment, minus the average change of its control silos. The sub-aggregate ATTs chosen with `agg` are averages of ATT(r,t)'s, and the aggregate ATT is an average of the sub-aggregate ATTs.

**Common adoption.** The aggregate ATT is the coefficient on the treatment indicator in a regression of the mean outcomes of every silo and period on silo and time fixed effects ([Karim, Webb, Austin, and Strumpf, 2026](https://arxiv.org/abs/2403.15910), Section 5.1). There are no sub-aggregate ATTs.

**Parameters:**

- **dir_path** (*string*):  
  A string specifying the filepath to the folder containing all of the `filled_diff_df_silo_name.csv`'s and `trends_data_silo_name.csv`'s.
  
- **agg** (*string, optional*):  
  A string which specifies the sub-aggregate ATTs under staggered adoption. Defaults to `"cohort"`. Options are:
  - `"cohort"`: one for each treatment time.
  - `"region"`: one for each treated silo.
  - `"simple"`: one for each treatment time and period.
  - `"rgt"`: one for each treated silo and period, i.e. the ATT(r,t)'s.
  - `"time"`: one for each number of periods since treatment.
  - `"calendar"`: one for each period.
  - `"policy"`: none, but one ATT for each policy (see `treated_policies`).
  - `"policy_cohort"`, `"policy_gt"`, `"policy_time"`, `"policy_calendar"`: one ATT for each policy, with the sub-aggregate ATTs of `"cohort"`, `"simple"`, `"time"`, and `"calendar"` within each policy.

- **weights** (*string, optional*):
  A string, one of: `"none"`, `"diff"`, `"att"`, or `"both"`. `"diff"` weights the control silos of each ATT(r,t) by their numbers of observations, `"att"` weights the ATT(r,t)'s by the numbers of treated observations, and `"both"` does both. Under common adoption, every option other than `"none"` weights by the number of observations of each silo and period. Defaults to the weighting method that was specified in the `empty_diff_df.csv` file. 

- **covariates** (*int, optional*):  
  An integer, either 0 (false) or 1 (true) which specifies whether to use the estimates that adjust for the covariates. Defaults to 0.

- **notyet** (*int, optional*):
  An integer, either 0 (false) or 1 (true). If set to true, silos that are treated later are used as controls before their treatment, in addition to the never-treated silos. Defaults to 0 (false).

- **nperm** (*int, optional*):
  An integer, defines the number of random permutations to consider for the randomization inference procedure. Defaults to 999. If there are fewer, all of them are used.

- **verbose** (*int, optional*):
  An integer value that controls progress reporting frequency during the randomization inference procedure. When set to a positive integer N, progress updates will be displayed every N permutations. Setting to 0 disables the progress messages. Defaults to 500.

- **seed** (*int, optional*):
  An integer which allows you to set the seed for the randomization inference procedure. If set to 0, does not set a seed. Defaults to 0.

- **ri_kernel_cutoff** (*int, optional*):
  The randomization inference p-values are kernel-smoothed ([Racine and MacKinnon, 2007](https://doi.org/10.1016/j.csda.2006.11.013)) if fewer than this number of permutations are used. Defaults to 99. Set to 0 for no smoothing.

- **implementation** (*string, optional*):
  Either `"blended"` or `"region"`. Defaults to the choice made in `undid_diff` (`"blended"` if both were chosen).

- **treated_policies** (*string, optional*):
  For the policy options of `agg`: every treated silo followed by its policy, e.g. `treated_policies(71 A 58 B)`.

- **combine_policies** (*int, optional*):
  An integer, either 0 (false) or 1 (true). For the policy options of `agg`, 1 also computes a pooled ATT, the average of the ATTs of the policies. Defaults to 0.

- **policy_weighting** (*string, optional*):
  The weights of the policies in the pooled ATT: `"equal"` (default), `"treated_obs"` (the numbers of treated observations), `"treated_cells"` (the numbers of ATT(r,t)'s), or `"treated_regions"` (the numbers of treated silos).

- **check_anon_size** (*int, optional*):
  An integer, either 0 (false) or 1 (true), which if toggled on, displays which silos enabled the 'anonymize_weights' argument in stage two, and the respective 'anonymize_size' values. Defaults to 0.

- **hc** (*int, optional*):
  An integer, either 0, 1, 2, 3, or 4, which specifies the heteroskedasticity-consistent covariance matrix estimator (HCCME) to use. Defaults to 1.

- **omit** (*string, optional*):
  Silo names separated by spaces, indicating any silos to omit from the analysis.

- **only** (*string, optional*):
  Silo names separated by spaces, indicating to only include these silos in the analysis.
```stata
undid_stage_three, dir_path("C:/Users/User/Documents/Files From Silos") seed(1)
Completed 500 of 999 permutations

undid: Sub-Aggregate ATTs
----------------------------------------------------------------------
               |                            Jackknife  Jackkn.      RI
Treatment Time |      ATT       SE   p-val         SE    p-val   p-val
---------------+------------------------------------------------------
1991           |   0.0545   0.0228   0.041          .        .   0.475
1993           |   0.0241   0.0152   0.157          .        .   0.694
1996           |   0.0606   0.0258   0.079          .        .   0.477
1997           |   0.0707   0.0242   0.022     0.0258    0.008   0.238
1998           |   0.0491   0.0340   0.209     0.0787    0.536   0.477
1999           |   0.0119   0.0052   0.264          .        .   0.889
2000           |  -0.0365   0.0338   0.476     0.0985    0.713   0.691
----------------------------------------------------------------------

------------------------------
   undid: Aggregate Results
------------------------------
Adoption: staggered
Aggregation: cohort
Weighting: both
Covariates: none
Periods: 1 year, from 1989 to 2000
Aggregate ATT: .04625188
Standard error: .01156683
p-value: .0071298
Jackknife SE: .01508832
Jackknife p-value: .00350035
RI p-value: .134
Permutations: 999

. return list

scalars:
                r(att) =  .0462518783817467
                 r(se) =  .0115668256385549
                  r(p) =  .0071298005717587
               r(jkse) =  .0150883157370733
                r(jkp) =  .0035003548132682
                r(rip) =  .134
              r(nperm) =  999
              r(perms) =  999

macros:
           r(adoption) : "staggered"
                r(agg) : "cohort"
     r(implementation) : "blended"
            r(weights) : "both"
         r(covariates) : "none"
             r(period) : "1 year"
         r(start_date) : "1989"
           r(end_date) : "2000"

matrices:
              r(undid) :  7 x 7
             r(att_rt) :  41 x 6
```

The jackknife leaves out one silo at a time. It needs at least two treated and two control silos, also for each sub-aggregate ATT. The matrix `r(att_rt)` contains the ATT(r,t)'s.

With different policies:
```stata
undid_stage_three, dir_path("C:/Users/User/Documents/Files From Silos") agg("policy_cohort") ///
    treated_policies(71 A 58 A 64 A 59 B 85 B 57 B 72 B 61 B 34 B 88 B) combine_policies(1)
```

#### Same results as `didint`

If the data can be pooled, the [didint](https://github.com/ebjamieson97/didint) package can be used instead. With `implementation("region")`, `undid_stage_three` gives the same results as `didint` with `ccc(region)`, although no silo shares its data. This example repeats [the first example of the didint guide](https://github.com/ebjamieson97/didint/blob/main/docs/guide.md#staggered-adoption), which uses all 51 silos and three covariates.

Here, the silos compute both implementations (`implementation("both")` in stage one), and `implementation()` in stage three sets which one is used. Run it in a new folder, because stage three reads all files of the silos in the folder.
```stata
import delimited "https://raw.githubusercontent.com/ebjamieson97/DiDInt.jl/main/test/data/merit.csv", clear asdouble

// The treatment time of every silo
quietly levelsof state, local(silos)
local treated "34 57 58 59 61 64 71 72 85 88"
local years   "2000 1998 1993 1997 1999 1996 1991 1998 1997 2000"
local times ""
foreach silo of local silos {
    local i : list posof "`silo'" in treated
    if `i' local time : word `i' of `years'
    else local time "control"
    local times "`times' `time'"
}

// Stage one
undid_init, silo_names(`silos') start_times(1989) end_times(2000) treatment_times(`times') filepath(".")
undid_diff, init_filepath("init.csv") date_format("yyyy") freq("year") ///
    covariates(male asian black) implementation("both") filepath(".")

// Stage two, which every silo would run on its own data
foreach silo of local silos {
    undid_stage_two if state == `silo', empty_diff_filepath("empty_diff_df.csv") silo_name("`silo'") ///
        time_column(year) outcome_column(coll) filepath(".")
}

// Stage three
undid_stage_three, dir_path(".") covariates(1) implementation("region") nperm(399) seed(1234)

undid: Sub-Aggregate ATTs
----------------------------------------------------------------------
               |                            Jackknife  Jackkn.      RI
Treatment Time |      ATT       SE   p-val         SE    p-val   p-val
---------------+------------------------------------------------------
1991           |   0.0553   0.0222   0.034          .        .   0.470
1993           |   0.0504   0.0162   0.017          .        .   0.475
1996           |   0.0424   0.0256   0.173          .        .   0.542
1997           |   0.0607   0.0236   0.037     0.0329    0.071   0.253
1998           |   0.0398   0.0407   0.373     0.0813    0.627   0.500
1999           |   0.0017   0.0035   0.707          .        .   0.985
2000           |  -0.0253   0.0333   0.586     0.0971    0.795   0.767
----------------------------------------------------------------------

------------------------------
   undid: Aggregate Results
------------------------------
Adoption: staggered
Aggregation: cohort
Weighting: both
Covariates: male asian black
Implementation: region
Periods: 1 year, from 1989 to 2000
Aggregate ATT: .04624138
Standard error: .00769881
p-value: .00095924
Jackknife SE: .01235155
Jackknife p-value: .00046902
RI p-value: .13
Permutations: 399
```

The estimates, standard errors, and p-values are those in the didint guide, also for each treatment time.

| | ATT | Standard error | Jackknife standard error |
|---|---|---|---|
| `didint` with `ccc(region)` | 0.0462414 | 0.0076988 | 0.0123516 |
| `undid_stage_three` with `implementation("region")` | 0.0462414 | 0.0076988 | 0.0123516 |

`implementation("blended")` uses the same files and gives an aggregate ATT of 0.0429.

#### 5. `undid_plot` - Plots parallel trends figures or event study plots

Combines all of the `trends_data_silo_name.csv` files and uses this data to plot parallel trends figures or event study plots.

**Parameters:**

- **dir_path** (*string, required*):  
  A string specifying the filepath to the folder containing all of the `trends_data_silo_name.csv`'s.

- **plot** (*string, optional*):
  Specifies the type of plot to make. Defaults to "conditional". Options are:
  - "conditional" (or "dis"): every silo, with the control silos in grey.
  - "agg": the average of the treated silos and the average of the control silos.
  - "silo": every treated silo and the average of the control silos.
  - "event": event study plot.
  - "conditional2": the change of each treated silo since the period before treatment, next to that of its control silos. With implementation "region", the gap from the treatment on is ATT(r,t).

- **weights** (*int, optional*):
  Either 1 (true) or 0 (false), which determines whether or not the weights should be used. Defaults to 1.

- **covariates** (*int, optional*):
  Either 1 (true) or 0 (false), which specifies whether to plot the covariate-adjusted mean outcomes. Defaults to 0 (false).

- **omit** (*string, optional*):
  Silo names separated by spaces, indicating any silos to omit from the plot.

- **only** (*string, optional*):
  Silo names separated by spaces, indicating to only include these silos in the plot.

- **treated_colours** (*string, optional*):
  Different colours separated by spaces, used to select the colours used for treated silos when the 'plot' argument is set to either "silo" or "conditional". Defaults to "cranberry maroon red orange_red dkorange sienna brown gold pink magenta purple".

- **control_colours** (*string, optional*):
  Different colours separated by spaces, used to select the colours used for control silos when the 'plot' argument is set to either "silo" or "conditional". By default, "conditional" shows them in grey. The other plots default to "navy dknavy blue midblue ltblue teal dkgreen emerald forest_green mint cyan".

- **ci** (*real, optional*):
  Between 0 and 1, used to indicate the confidence interval for event study plots, i.e. when the 'plot' argument is set to  "event". Setting to 0 toggles off the confidence intervals. Defaults to 0.95.

- **event_window** (*numlist, optional*):
  If supplied, determines the periods before (the first value) and the periods after (the second value) the event that should be included in the plot.

- **groupmin** (*int, optional*):
  Confidence intervals of the event study plot are only drawn for estimates from at least this number of treated silos. Defaults to 3.

- **hc** (*int, optional*):
  An integer, either 0, 1, 2, 3, or 4, which specifies the heteroskedasticity-consistent covariance matrix estimator (HCCME) to use for event study standard errors. Defaults to 1.

- **treated_silos** (*string, optional*):
  The treated silos to show when the 'plot' argument is set to "conditional2". Defaults to all of them.

- **controls** (*string, optional*):
  Either "average" (default) or "separate": whether "conditional2" shows the average of the control silos or every control silo.

- **notyet** (*int, optional*):
  Either 1 (true) or 0 (false). If 1, "conditional2" also uses silos that are treated later as controls before their treatment. Defaults to 0.
```stata
undid_plot, dir_path("C:/Users/User/Documents/Files From Silos") plot("event") ci(0.90) event_window(-7 7)
```

![event study plot](./images/event_study.png)

```stata
undid_plot, dir_path("C:/Users/User/Documents/Files From Silos") plot("conditional2") treated_silos(71 58 64 59)
```

![changes since the period before treatment](./images/conditional2.png)

### Appendix

#### Compatible Date Formats
- `ddmonyyyy` → 25aug1990
- `yyyym00` → 1990m8
- `yyyy/mm/dd` → 1990/08/25
- `yyyy-mm-dd` → 1990-08-25
- `yyyymmdd` → 19900825
- `yyyy/dd/mm` → 1990/25/08
- `yyyy-dd-mm` → 1990-25-08
- `yyyyddmm` → 19902508
- `dd/mm/yyyy` → 25/08/1990
- `dd-mm-yyyy` → 25-08-1990
- `ddmmyyyy` → 25081990
- `mm/dd/yyyy` → 08/25/1990
- `mm-dd-yyyy` → 08-25-1990
- `mmddyyyy` → 08251990
- `mm/yyyy` → 08/1990
- `mm-yyyy` → 08-1990
- `mmyyyy` → 081990
- `yyyy` → 1990