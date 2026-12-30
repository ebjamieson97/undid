/*------------------------------------*/
/*undid_init*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/
cap program drop undid_init
program define undid_init
    version 16
    syntax , silo_names(string asis) start_times(string) end_times(string) ///
             treatment_times(string) [covariates(string)] ///
             [filename(string) filepath(string)]

    if "`filename'" == "" local filename "init.csv"

    // The checks and the file are in undid_stage_one.mata
    _undid_mata
    mata: und_start(); und_init()
end

/*--------------------------------------*/
/* Change Log */
/*--------------------------------------*/
*3.0.0 - silo names can have spaces if they are in quotes, clearer error messages
*1.0.0 - created function
