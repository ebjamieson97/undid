// setup.do: what every certification script of undid starts with. Run the scripts from the folder
// tests (certify.do runs them all). They use the version of the package in the folder above.
// The data are in the folder data:
//   staggered, common   CSV files of stage two for the merit data (12 states)
//   reference           simulated data sets with the results of the R package undidR 4.0.0

version 16
clear all
set more off
set varabbrev off
foreach folder in helpers mata stage_one stage_two stage_three {
    quietly adopath ++ "`c(pwd)'/../package_functions/`folder'"
}
_undid_mata

// fails_with "text" : command       the command must stop with an error message that contains text
capture program drop fails_with
program define fails_with
    gettoken text 0 : 0
    gettoken colon 0 : 0
    mata: test_clear()
    capture noisily `0'
    if _rc == 0 {
        display as error `"no error, but expected: `text'"'
        exit 9
    }
    mata: st_local("found", strofreal(strpos(test_error(), st_local("text")) > 0))
    if `found' == 0 {
        display as error `"expected: `text'"'
        mata: test_error()
        exit 9
    }
end

// warns_with "text" : command       the command must give exactly one warning that contains text
capture program drop warns_with
program define warns_with
    gettoken text 0 : 0
    gettoken colon 0 : 0
    `0'
    mata: st_local("count", strofreal(test_count(st_local("text"))))
    if `count' != 1 {
        display as error `"`count' warnings with: `text'"'
        mata: test_warnings()
        exit 9
    }
end

mata:
mata set matastrict off

void test_clear()
{
    external string scalar und_last_error
    external string colvector und_warnings
    und_last_error = ""
    und_warnings = J(0, 1, "")
}

string scalar test_error()
{
    external string scalar und_last_error
    return(und_last_error)
}

string colvector test_warnings()
{
    external string colvector und_warnings
    return(und_warnings)
}

real scalar test_count(string scalar text)
{
    string colvector found
    found = test_warnings()
    return(rows(found) ? sum(strpos(found, text) :> 0) : 0)
}

// Are two cells of CSV files the same: equal text, or numbers that differ by rounding only
real matrix test_same(string matrix a, string matrix b)
{
    real matrix x, y
    x = strtoreal(a)
    y = strtoreal(b)
    return(a :== b :| ((x :< .) :& (y :< .) :& (abs(x - y) :<= 1e-8 * abs(x) :+ 1e-10)))
}
end
