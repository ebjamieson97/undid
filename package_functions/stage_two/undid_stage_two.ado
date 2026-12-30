/*------------------------------------*/
/*undid_stage_two*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/
cap program drop undid_stage_two
program define undid_stage_two
    version 16
    syntax [if] [in], empty_diff_filepath(string) silo_name(string) ///
            time_column(varname) outcome_column(varname) [silo_date_format(string) ///
            consider_covariates(int 1) filepath(string) anonymize_weights(int 0) anonymize_size(int 5) ///
            factor(varlist)]

    // The observations to use
    marksample touse, novarlist
    quietly count if `touse'
    if r(N) == 0 error 2000

    // The computations are in undid_first_stage.mata and undid_stage_two.mata
    _undid_mata
    tempname frame
    local current_frame = c(frame)
    nobreak {
        quietly frame create `frame'
        capture noisily break mata: und_start(); und_stage_two("`frame'", "`touse'")
        local rc = _rc
        quietly frame change `current_frame'
        capture frame drop `frame'
    }
    if `rc' exit `rc'
end

/*--------------------------------------*/
/* Change Log */
/*--------------------------------------*/
*3.0.0 - trends data have covariate-adjusted time effects (lambda_covariates), only trends data for common adoption and for implementation(region), categorical covariates (string variables and the factor option), observations with missing values are dropped with a warning, collinear covariates are reported, date variables and years can be used as time_column
*1.1.0 - added rows in the trends_data CSV files to indicate NA (missing) values, this aligns with undidR procedure
*1.0.1 - made two levelsof commands quiet 
*1.0.0 - created function
