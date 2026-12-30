/*------------------------------------*/
/*undid_diff*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/
cap program drop undid_diff
program define undid_diff
    version 16
    syntax, init_filepath(string) date_format(string) freq(string) ///
            [covariates(string) freq_multiplier(int 1) weights(string) ///
            filename(string) filepath(string) implementation(string)]

    if "`filename'" == "" local filename "empty_diff_df.csv"

    // The checks and the file are in undid_stage_one.mata
    _undid_mata
    tempname frame
    local current_frame = c(frame)
    nobreak {
        quietly frame create `frame'
        capture noisily break mata: und_start(); und_diff("`frame'")
        local rc = _rc
        quietly frame change `current_frame'
        capture frame drop `frame'
    }
    if `rc' exit `rc'
end

/*--------------------------------------*/
/* Change Log */
/*--------------------------------------*/
*3.0.0 - added the implementation option, periods follow the rules of the didint packages, silos treated at or before the start time are left out and silos treated after the end time are controls
*1.0.0 - created function
