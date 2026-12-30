// test_stage_one.do: undid_init and undid_diff

do setup.do
frame create test
local folder "`c(tmpdir)'/undid_test_one"
capture mkdir "`folder'"

// The files for the merit data are those of undidR
capture program drop same_file
program define same_file
    args path1 path2
    mata: test_same_file("`path1'", "`path2'")
end
mata:
void test_same_file(string scalar path1, string scalar path2)
{
    struct und_csv scalar a, b
    a = und_read_csv(path1, "test")
    b = und_read_csv(path2, "test")
    assert(a.names == b.names & a.values == b.values)
}
end
foreach adoption in staggered common {
    quietly import delimited using data/`adoption'/init.csv, clear stringcols(_all) varnames(1)
    quietly levelsof silo_name, local(silos)
    local names ""
    local times ""
    forvalues i = 1/`= _N' {
        local names "`names' `= silo_name[`i']'"
        local times "`times' `= treatment_time[`i']'"
    }
    undid_init, silo_names("`names'") start_times("1989") end_times("2000") treatment_times("`times'") filepath("`folder'")
    same_file "`folder'/init.csv" data/`adoption'/init.csv
    undid_diff, init_filepath("`folder'/init.csv") date_format("yyyy") freq("year") ///
        covariates("asian black male") implementation("`= cond("`adoption'" == "common", "blended", "both")'") filepath("`folder'") filename("diff.csv")
    same_file "`folder'/diff.csv" data/`adoption'/empty_diff_df.csv
}

// The names can be in several pieces, and names with spaces in quotes
undid_init, silo_names("a b" " c") start_times("2000 2000 2000") end_times("2004") ///
    treatment_times("2002 control" " control") covariates("x1 x2") filepath("`folder'")
quietly import delimited using "`folder'/init.csv", clear varnames(1) stringcols(_all)
assert _N == 3 & silo_name[3] == "c" & treatment_time[1] == "2002" & covariates[1] == "x1;x2"
undid_init, silo_names("Nova Scotia" "Quebec") start_times("2000") end_times("2004") ///
    treatment_times("2002 control") filepath("`folder'") filename("spaces.csv")
quietly import delimited using "`folder'/spaces.csv", clear varnames(1) stringcols(_all)
assert _N == 2 & silo_name[1] == "Nova Scotia"

// Errors of undid_init
local rest start_times("2000") end_times("2004") filepath("`folder'")
fails_with "must have the same number of entries" : undid_init, silo_names("a b c") treatment_times("2002 control") `rest'
fails_with "at least two silos" : undid_init, silo_names("a") treatment_times("2002") `rest'
fails_with "listed more than once" : undid_init, silo_names("a a") treatment_times("2002 control") `rest'
fails_with "must be control" : undid_init, silo_names("a b") treatment_times("2002 2003") `rest'
fails_with "must be a date" : undid_init, silo_names("a b") treatment_times("control control") `rest'
fails_with "same date format" : undid_init, silo_names("a b") treatment_times("2002m1 control") `rest'
fails_with "must end in .csv" : undid_init, silo_names("a b") treatment_times("2002 control") `rest' filename("init.txt")
fails_with "does not exist" : undid_init, silo_names("a b") treatment_times("2002 control") start_times("2000") ///
    end_times("2004") filepath("`folder'/no such folder")

// Errors and warnings of undid_diff
undid_init, silo_names("a b c d") treatment_times("2002 2004 2009 control") `rest'
local start init_filepath("`folder'/init.csv") filepath("`folder'")
warns_with "treated after the end time" : undid_diff, `start' date_format("yyyy") freq("year")
fails_with "is not recognized" : undid_diff, `start' date_format("yy") freq("year")
fails_with "does not match the date format" : undid_diff, `start' date_format("yyyy-mm-dd") freq("year")
fails_with "freq must be one of" : undid_diff, `start' date_format("yyyy") freq("decade")
fails_with "positive integer" : undid_diff, `start' date_format("yyyy") freq("year") freq_multiplier(0)
fails_with "only one period" : undid_diff, `start' date_format("yyyy") freq("year") freq_multiplier(10)
fails_with "implementation must be" : undid_diff, `start' date_format("yyyy") freq("year") implementation("int")
fails_with "weights must be one of" : undid_diff, `start' date_format("yyyy") freq("year") weights("standard")
fails_with "could not be found" : undid_diff, init_filepath("nothing.csv") date_format("yyyy") freq("year")
undid_init, silo_names("a b c") treatment_times("2000 2004 control") `rest'
warns_with "treated at or before the start time" : undid_diff, `start' date_format("yyyy") freq("year")
undid_init, silo_names("a b c") treatment_times("2003 2004 control") `rest'
warns_with "THE ESTIMATES MAY BE BIASED" : undid_diff, `start' date_format("yyyy") freq("year") freq_multiplier(2)

// Days and months with one digit, and covariates separated by commas
file open csv using "`folder'/init.csv", write text replace
file write csv "silo_name,start_time,end_time,treatment_time,covariates" _n
foreach silo in "a,1/1/2010,12/31/2017,7/1/2013" "b,1/1/2010,12/31/2017,10/15/2014" "c,1/1/2010,12/31/2017,control" {
    file write csv `"`silo',"age, educ""' _n
}
file close csv
undid_diff, `start' date_format("mm/dd/yyyy") freq("year")
quietly import delimited using "`folder'/empty_diff_df.csv", clear varnames(1) stringcols(_all)
assert gvar[1] == "01/01/2014" & end_time[1] == "12/31/2017" & covariates[1] == "age;educ"
fails_with "does not match the date format" : undid_diff, `start' date_format("mm-dd-yyyy") freq("year")
undid_init, silo_names("a b") start_times("1jan2010") end_times("31dec2017") treatment_times("15oct2013 control") filepath("`folder'")
undid_diff, `start' date_format("ddmonyyyy") freq("year")
fails_with "names have a slash: A/B" : undid_init, silo_names("A/B c") start_times("2000") end_times("2004") ///
    treatment_times("2002 control") filepath("`folder'")

// Dates that are months
foreach separator in "-" "/" "" {
    undid_init, silo_names("a b c") start_times("01`separator'2000") end_times("06`separator'2000") ///
        treatment_times("03`separator'2000 04`separator'2000 control") filepath("`folder'")
    undid_diff, `start' date_format("mm`separator'yyyy") freq("month")
    quietly import delimited using "`folder'/empty_diff_df.csv", clear varnames(1) stringcols(_all)
    assert gvar[1] == "03`separator'2000" & diff_times[1] == "03`separator'2000;02`separator'2000"
}

// A treatment inside a period starts with the next period
undid_init, silo_names("a b") start_times("2000-01-01") end_times("2009-12-31") treatment_times("2005-07-01 control") filepath("`folder'")
undid_diff, `start' date_format("yyyy-mm-dd") freq("year")
quietly import delimited using "`folder'/empty_diff_df.csv", clear varnames(1) stringcols(_all)
assert common_treatment_time[1] == "2005-07-01"
