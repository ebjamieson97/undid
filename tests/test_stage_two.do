// test_stage_two.do: undid_stage_two. test_reference.do has the comparison of its results.

do setup.do
frame create test
local folder "`c(tmpdir)'/undid_test_two"
capture mkdir "`folder'"
quietly undid_init, silo_names("a b c") start_times("2000") end_times("2007") treatment_times("2003 2005 control") filepath("`folder'")
quietly undid_diff, init_filepath("`folder'/init.csv") date_format("yyyy") freq("year") covariates("x1 group") ///
    implementation("both") filepath("`folder'")

// Every silo has 40 observations per year
set seed 1
quietly set obs 960
generate str1 silo = word("a b c", ceil(_n / 320))
generate year = 2000 + mod(_n, 8)
generate x1 = rnormal()
generate group = 1 + floor(3 * runiform())
generate y = 0.5 * x1 + 0.2 * group + 0.1 * year + rnormal()
generate str4 year_text = string(year)
generate day = mdy(1, 1, year)
format day %td
generate month = ym(year, 1)
format month %tm
generate str5 group_text = "g" + string(group)
tempfile panel
quietly save `panel'

mata:
string matrix test_values(string scalar path)
{
    struct und_csv scalar csv
    csv = und_read_csv(path, "test")
    return(csv.values)
}
end
local two undid_stage_two if silo == "a", empty_diff_filepath("`folder'/empty_diff_df.csv") silo_name("a") ///
    outcome_column(y) filepath("`folder'")
quietly `two' time_column(year_text) silo_date_format("yyyy") factor(group)
mata: filled = test_values("`folder'/filled_diff_df_a.csv")
mata: trends = test_values("`folder'/trends_data_a.csv")
mata: assert(rows(trends) == 8)

// The dataset is not changed
quietly cf _all using `panel'

// Years, date variables, and text for the categories give the same files
foreach time in year day month {
    quietly `two' time_column(`time') factor(group)
    mata: assert(filled == test_values("`folder'/filled_diff_df_a.csv") & trends == test_values("`folder'/trends_data_a.csv"))
}
drop group
rename group_text group
quietly `two' time_column(year)
mata: assert(filled == test_values("`folder'/filled_diff_df_a.csv") & trends == test_values("`folder'/trends_data_a.csv"))

// The means and the first difference, computed with Stata
quietly use `panel', clear
quietly `two' time_column(year)
preserve
quietly import delimited using "`folder'/trends_data_a.csv", clear varnames(1) stringcols(_all)
local mean_2001 = mean_outcome[2]
local lambda_2001 = lambda_covariates[2]
restore
quietly summarize y if silo == "a" & year == 2001
assert reldif(r(mean), `mean_2001') < 1e-10
quietly areg y ib2000.year x1 group if silo == "a", absorb(silo)
local slope = _b[x1]
local slope_group = _b[group]
quietly generate adjusted = y - `slope' * x1 - `slope_group' * group if silo == "a"
quietly summarize adjusted if year == 2001
assert reldif(r(mean), `lambda_2001') < 1e-8
drop adjusted

// Rounding of the numbers of observations
quietly `two' time_column(year) anonymize_weights(1) anonymize_size(25)
preserve
quietly import delimited using "`folder'/trends_data_a.csv", clear varnames(1)
assert n == 50 & anonymize_size == 25
restore

// Without the covariates
quietly `two' time_column(year) consider_covariates(0)
preserve
quietly import delimited using "`folder'/trends_data_a.csv", clear varnames(1) stringcols(_all)
assert lambda_covariates == "NA" & mean_outcome != "NA"
restore

// Only the trends data for the implementation "region"
quietly undid_diff, init_filepath("`folder'/init.csv") date_format("yyyy") freq("year") implementation("region") ///
    filepath("`folder'") filename("region.csv")
erase "`folder'/filled_diff_df_a.csv"
quietly undid_stage_two if silo == "a", empty_diff_filepath("`folder'/region.csv") silo_name("a") time_column(year) ///
    outcome_column(y) filepath("`folder'")
capture confirm file "`folder'/filled_diff_df_a.csv"
assert _rc == 601
confirm file "`folder'/trends_data_a.csv"

// Warnings
quietly replace x1 = . in 1/5
warns_with "missing values" : `two' time_column(year)
quietly use `panel', clear
quietly generate collinear = 2 * x1
quietly undid_diff, init_filepath("`folder'/init.csv") date_format("yyyy") freq("year") covariates("x1 collinear") ///
    filepath("`folder'") filename("collinear.csv")
warns_with "Collinear covariates were dropped" : undid_stage_two if silo == "a", ///
    empty_diff_filepath("`folder'/collinear.csv") silo_name("a") time_column(year) outcome_column(y) filepath("`folder'")
quietly drop if year == 2002
warns_with "No obs found for" : `two' time_column(year)

// Errors
quietly use `panel', clear
fails_with "silo_date_format must be specified" : `two' time_column(year_text)
fails_with "does not match the date format" : `two' time_column(year_text) silo_date_format("yyyy-mm-dd")
fails_with "anonymize_size must be" : `two' time_column(year) anonymize_weights(1) anonymize_size(0)
fails_with "consider_covariates must be" : `two' time_column(year) consider_covariates(2)
fails_with "is not in the empty_diff_df.csv" : undid_stage_two, empty_diff_filepath("`folder'/empty_diff_df.csv") ///
    silo_name("z") time_column(year) outcome_column(y) filepath("`folder'")
fails_with "must be a numeric variable" : undid_stage_two, empty_diff_filepath("`folder'/empty_diff_df.csv") ///
    silo_name("a") time_column(year) outcome_column(group_text) filepath("`folder'")
quietly keep if year > 2004
quietly undid_init, silo_names("a b") start_times("2000") end_times("2007") treatment_times("2003 control") ///
    filepath("`folder'") filename("common_init.csv")
quietly undid_diff, init_filepath("`folder'/common_init.csv") date_format("yyyy") freq("year") filepath("`folder'") ///
    filename("common.csv")
fails_with "at least one observation before" : undid_stage_two if silo == "a", ///
    empty_diff_filepath("`folder'/common.csv") silo_name("a") time_column(year) outcome_column(y) filepath("`folder'")
drop x1
fails_with "Could not find the covariates" : `two' time_column(year)
