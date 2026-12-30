// test_stage_three.do: undid_stage_three on the merit data (12 states). The numbers are those of
// the R package undidR 4.0.0.

do setup.do

// adoption, agg, covariates, implementation, ATT, standard error, jackknife standard error
capture program drop check
program define check
    args adoption agg covariates implementation att se jkse
    quietly undid_stage_three, dir_path("data/`adoption'") agg(`agg') covariates(`covariates') ///
        implementation(`implementation') nperm(400)
    assert r(adoption) == "`adoption'"
    assert reldif(r(att), `att') < 1e-7 & reldif(r(se), `se') < 1e-7 & reldif(r(jkse), `jkse') < 1e-7
end
check staggered cohort   0 blended .0758568774 .0358027781 .0406666638
check staggered region   1 blended .0724957456 .0262040168 .0356810336
check staggered calendar 1 region  .0765012486 .0122624477 .0343399241
check staggered simple   0 blended .0758568774 .0191824051 .0406666638
check common    cohort   1 region  .0205499582 .0386745861 .0381278468

// Without covariates both implementations are the same
quietly undid_stage_three, dir_path("data/staggered") nperm(1)
local att = r(att)
matrix blended = r(att_rt)
matrix blended = blended[1..., 1]
quietly undid_stage_three, dir_path("data/staggered") nperm(1) implementation(region)
assert reldif(`att', r(att)) < 1e-12
matrix region = r(att_rt)
matrix region = region[1..., 1]
assert mreldif(blended, region) < 1e-12

// The default is cohort, with the weights of stage one
assert r(agg) == "cohort" & r(weights) == "both" & r(period) == "1 year" & r(start_date) == "1989"
assert rowsof(r(undid)) == 5 & colsof(r(undid)) == 7

// Trends data from earlier versions do not have the weights chosen in stage one. The filled diff
// files do.
tempfile folder
mkdir "`folder'"
local files : dir "data/staggered" files "*.csv"
foreach file of local files {
    quietly import delimited using "data/staggered/`file'", clear stringcols(_all) varnames(1) case(preserve)
    if strpos("`file'", "trends_data_") == 1 drop weights
    else capture replace weights = "none"
    quietly export delimited using "`folder'/`file'", replace
}
clear
quietly undid_stage_three, dir_path("`folder'") nperm(400)
assert r(weights) == "none"
foreach file of local files {
    erase "`folder'/`file'"
}
rmdir "`folder'"

// The same seed gives the same p-values
quietly undid_stage_three, dir_path("data/staggered") seed(5) nperm(500)
matrix first = r(undid)
quietly undid_stage_three, dir_path("data/staggered") seed(5) nperm(500)
assert mreldif(first, r(undid)) == 0

// Few permutations: all of them are used
warns_with "Setting nperm to" : undid_stage_three, dir_path("data/common") nperm(1000)
assert r(perms) == 5

// Policies
quietly undid_stage_three, dir_path("data/staggered") agg(policy_cohort) nperm(400) combine_policies(1) ///
    treated_policies(71 A 58 A 64 A 59 "B 2" 85 "B 2" 57 "B 2")
matrix policies = r(policies)
assert rowsof(policies) == 3
assert reldif(policies[1, 1], (policies[2, 1] + policies[3, 1]) / 2) < 1e-12

// omit() and only() are two ways to say the same
quietly undid_stage_three, dir_path("data/staggered") omit(71 73) nperm(400)
local att = r(att)
quietly undid_stage_three, dir_path("data/staggered") only(46 54 23 86 32 58 64 59 85 57) nperm(400)
assert `att' == r(att)

// A name that is not in the data
warns_with "names in omit() are not silos in the data: 72" : undid_stage_three, dir_path("data/staggered") omit(72 71 73) nperm(400)
assert `att' == r(att)

// A second copy of a file is an error. Empty rows are ignored.
foreach kind in filled_diff_df trends_data {
    tempfile copies
    mkdir "`copies'"
    local files : dir "data/staggered" files "*.csv"
    foreach file of local files {
        quietly copy "data/staggered/`file'" "`copies'/`file'"
    }
    quietly copy "data/staggered/`kind'_71.csv" "`copies'/`kind'_71 (1).csv"
    fails_with "The silo 71 is in more than one CSV file: `kind'_71 (1).csv, `kind'_71.csv" : undid_stage_three, dir_path("`copies'")
}
erase "`copies'/trends_data_71 (1).csv"
quietly undid_stage_three, dir_path("data/staggered") nperm(400)
local att = r(att)
foreach file of local files {
    file open csv using "`copies'/`file'", read text
    file read csv line
    file close csv
    local commas = strlen("`line'") - strlen(subinstr("`line'", ",", "", .))
    file open csv using "`copies'/`file'", write text append
    file write csv (`commas' * ",") _n
    file close csv
}
quietly undid_stage_three, dir_path("`copies'") nperm(400)
assert reldif(`att', r(att)) < 1e-12

// A silo without one of its two files is left out, with a warning
erase "`copies'/filled_diff_df_58.csv"
warns_with "a trends_data CSV file but no filled_diff_df CSV file in the folder, so they are left out: 58" : ///
    undid_stage_three, dir_path("`copies'") nperm(400)
local att = r(att)
quietly undid_stage_three, dir_path("data/staggered") omit(58) nperm(400)
assert reldif(`att', r(att)) < 1e-12
quietly undid_stage_three, dir_path("`copies'") implementation(region) nperm(400)
erase "`copies'/trends_data_57.csv"
warns_with "a filled_diff_df CSV file but no trends_data CSV file in the folder, so they are left out: 57" : ///
    undid_stage_three, dir_path("`copies'") implementation(region) nperm(400)

// A silo whose files have other periods
file open csv using "`copies'/trends_data_57.csv", write text
file write csv "silo_name,treatment_time,time,mean_outcome,lambda_covariates,covariates,date_format,freq,n,weights,implementation" _n
forvalues year = 1989(2)1999 {
    file write csv "57,1998,`year',1,1,none,yyyy,2 years,10,both,blended" _n
}
file close csv
fails_with "made with another empty_diff_df.csv than those of the other silos, as they have other periods: 57" : ///
    undid_stage_three, dir_path("`copies'")

// Files that cannot be read
file open csv using "`copies'/trends_data_57.csv", write text replace
file write csv "silo_name;time;mean_outcome" _n "57;1989;1" _n
file close csv
fails_with "has semicolons between the values" : undid_stage_three, dir_path("`copies'")
file open csv using "`copies'/trends_data_57.csv", write text replace
file write csv "name,mean" _n "57,1" _n
file close csv
fails_with "trends_data_57.csv is not a trends data CSV file: it has no column silo_name" : undid_stage_three, dir_path("`copies'")

// Errors and warnings
local three undid_stage_three, dir_path("data/staggered")
fails_with "agg must be one of" : `three' agg(state)
fails_with "weights must be one of" : `three' weights(all)
fails_with "hc must be one of" : `three' hc(5)
fails_with "nperm must be greater" : `three' nperm(0)
fails_with "covariates must be set" : `three' covariates(2)
fails_with "notyet must be set" : `three' notyet(3)
fails_with "implementation must be one of" : `three' implementation(int)
fails_with "has no policy for" : `three' agg(policy) treated_policies(71 A)
fails_with "pairs of a treated silo" : `three' agg(policy) treated_policies(71)
fails_with "are not treated silos" : `three' agg(policy) treated_policies(73 A)
fails_with "No data remaining" : `three' only(1)
fails_with "does not exist" : undid_stage_three, dir_path("no such folder")
warns_with "notyet is not applicable" : undid_stage_three, dir_path("data/common") notyet(1)
warns_with "2 treated silos and 2 control silos" : undid_stage_three, dir_path("data/staggered") only(71 58 73) nperm(400)
assert r(jkse) == .
