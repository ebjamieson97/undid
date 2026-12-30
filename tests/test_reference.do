// test_reference.do: all stages on 20 simulated data sets, compared with the R package undidR:
// the CSV files, the results, and the numbers of errors and warnings of every step. The random
// numbers that R used for the aggregations "region" and "rgt" are in the files uniform_#.csv.

do setup.do
mata: mata drop und_uniform()
frame create test

mata:
mata set matastrict off
test_file = ""
test_messages = J(0, 1, "")

real matrix und_uniform(real scalar r, real scalar c)
{
    external string scalar test_file
    real colvector u
    if (test_file == "") return(runiform(r, c))
    u = strtoreal(cat(test_file)[|2 \ .|])
    return(colshape(u[|1 \ r * c|], r)')
}

// Every warning and error of a step, as "case|step|W" or "case|step|E"
void test_log(string scalar step, real scalar rc)
{
    external string colvector test_messages
    test_messages = test_messages \ J(rows(test_warnings()), 1, step + "|W")
    if (rc) test_messages = test_messages \ (step + "|E")
    if (rc) test_clear()
}

void test_compare_messages()
{
    external string colvector test_messages
    string colvector expected
    expected = st_sdata(., "case") :+ "|" :+ st_sdata(., "step") :+ "|" :+ substr(st_sdata(., "message"), 1, 1)
    assert(sort(expected, 1) == sort(test_messages, 1))
}

// The file of a step against the one of undidR
void test_compare_files(string scalar path1, string scalar path2)
{
    struct und_csv scalar a, b
    a = und_read_csv(path1, "test")
    b = und_read_csv(path2, "test")
    assert(a.names == b.names & rows(a.values) == rows(b.values))
    assert(all(test_same(a.values, b.values)))
}

// Keeps the results of undid_stage_three in Mata, by table
void test_keep_results()
{
    external transmorphic test_results
    string rowvector names, statistics
    real rowvector values
    real scalar j

    test_results = asarray_create()
    names = ("undid", "att_rt", "policies")
    for (j = 1; j <= 3; j++) {
        asarray(test_results, names[j], st_matrix("r(" + names[j] + ")"))
        asarray(test_results, names[j] + " columns", st_matrixcolstripe("r(" + names[j] + ")")[, 2]')
    }
    statistics = ("att", "se", "p", "jkse", "jkp", "rip")
    values = J(1, 6, .)
    for (j = 1; j <= 6; j++) values[j] = st_numscalar("r(" + statistics[j] + ")")
    asarray(test_results, "aggregate", values)
    asarray(test_results, "aggregate columns", ("ATT", "SE", "pval", "JKNIFE_SE", "JKNIFE_pval", "RI_pval"))
    asarray(test_results, "adoption", st_global("r(adoption)"))
}

// Compares them with the results of undidR in the active dataset
void test_compare_results(string scalar case_id, string scalar call, real scalar policies)
{
    external transmorphic test_results
    real colvector selected
    real matrix found
    real scalar i, k, n_compared
    string matrix data, names
    string scalar table, name

    names = ("att", "ATT" \ "se", "SE" \ "pval", "pval" \ "jknife_se", "JKNIFE_SE" \ "jknife_pval", "JKNIFE_pval" \
             "ri_pval", "RI_pval" \ "weights", "W" \ "policy_weight", "W" \ "n_t", "n_t")
    selected = und_which(st_sdata(., "case") :== case_id :& st_sdata(., "call") :== call)
    data = st_sdata(selected, ("table", "row", "column", "value"))
    n_compared = 0
    for (i = 1; i <= rows(data); i++) {
        if (data[i, 3] == "adoption") assert(data[i, 4] == asarray(test_results, "adoption"))
        if (data[i, 1] == "specs" | !anyof(names[, 1], data[i, 3])) continue
        table = (data[i, 1] == "sub" ? "undid" : data[i, 1])
        if (table == "agg") table = (policies ? "policies" : "aggregate")
        name = names[selectindex(names[, 1] :== data[i, 3]), 2]
        k = selectindex(asarray(test_results, table + " columns") :== name)
        found = asarray(test_results, table)
        found = found[strtoreal(data[i, 2]), k]
        assert(data[i, 4] == "NA" ? found >= . : test_same(data[i, 4], strofreal(found, "%24.17g")))
        n_compared++
    }
    assert(n_compared > 0)
}
end

tempfile calls results cases
quietly import delimited using data/reference/calls.csv, clear stringcols(_all) varnames(1)
quietly save `calls'
quietly import delimited using data/reference/results.csv, clear stringcols(_all) varnames(1)
quietly save `results'
quietly import delimited using data/reference/cases.csv, clear stringcols(_all) varnames(1)
quietly save `cases'
local n_cases = _N
local folder "`c(tmpdir)'/undid_test_reference"
capture mkdir "`folder'"

forvalues i = 1/`n_cases' {
    use `cases', clear
    foreach name of varlist _all {
        local `name' = `name'[`i']
    }
    local id "`case'"
    local reference "data/reference/`id'"
    local output "`folder'/`id'"
    capture mkdir "`output'"
    local old : dir "`output'" files "*.csv"
    foreach file of local old {
        erase "`output'/`file'"
    }
    display "`id'"
    mata: test_file = ""

    // Stage one
    local multiplier = max(1, `mult')
    capture undid_diff, init_filepath("`reference'/init.csv") date_format("`date_format'") freq("`freq'") ///
        freq_multiplier(`multiplier') covariates("`covariates'") weights("`weights'") filepath("`output'") ///
        implementation("`implementation'")
    local rc = _rc
    mata: test_log("`id'|diff", `rc')
    if `rc' continue

    // Stage two at every silo
    quietly import delimited using "`output'/empty_diff_df.csv", clear stringcols(_all) varnames(1)
    quietly levelsof silo_name, local(silos)
    if "`factor'" != "" local factor "factor(`factor')"
    local size = max(1, `anonymize')
    foreach silo of local silos {
        quietly import delimited using "`reference'/data.csv", clear asdouble case(preserve) varnames(1) stringcols(1 2)
        capture undid_stage_two if silo == "`silo'", empty_diff_filepath("`output'/empty_diff_df.csv") ///
            silo_name("`silo'") time_column(time) outcome_column(y) silo_date_format("`date_format'") ///
            filepath("`output'") anonymize_weights(`= `anonymize' > 0') anonymize_size(`size') `factor'
        mata: test_log("`id'|two `silo'", `= _rc')
    }
    local files : dir "`reference'" files "*.csv"
    foreach file of local files {
        if inlist("`file'", "init.csv", "data.csv") | substr("`file'", 1, 8) == "uniform_" continue
        mata: test_compare_files("`reference'/`file'", "`output'/`file'")
    }

    // Stage three
    use `calls', clear
    quietly keep if case == "`id'"
    local n_calls = _N
    forvalues j = 1/`n_calls' {
        use `calls', clear
        quietly keep if case == "`id'"
        foreach name of varlist _all {
            local q_`name' = `name'[`j']
        }
        local policies = subinstr(subinstr("`q_policies'", "=", " ", .), "|", " ", .)
        local covariates = "`q_covariates'" == "TRUE"
        local notyet = "`q_notyet'" == "TRUE"
        local combine = "`q_combine'" == "TRUE"
        local nperm = real("`q_nperm'")
        mata: test_file = "`reference'/uniform_`q_call'.csv"
        mata: test_file = (fileexists(test_file) ? test_file : "")
        capture undid_stage_three, dir_path("`output'") agg(`q_agg') weights(`q_weights') covariates(`covariates') ///
            notyet(`notyet') hc(`q_hc') nperm(`nperm') verbose(0) ri_kernel_cutoff(`q_cutoff') ///
            implementation(`q_implementation') treated_policies(`policies') combine_policies(`combine') ///
            policy_weighting(`q_policy_weighting') omit(`q_omit')
        local rc = _rc
        mata: test_log("`id'|three `q_call'", `rc')
        if `rc' continue
        mata: test_keep_results()
        use `results', clear
        mata: test_compare_results("`id'", "`q_call'", `= substr("`q_agg'", 1, 6) == "policy"')
    }
}
quietly import delimited using data/reference/messages.csv, clear stringcols(_all) varnames(1) bindquote(strict)
mata: test_compare_messages()
