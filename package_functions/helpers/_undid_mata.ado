/*------------------------------------*/
/*_undid_mata*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/

// Makes the Mata functions of the package available. They come as source files (undid_*.mata),
// which are compiled once per Stata session, the first time that a command of the package is run.

cap program drop _undid_mata
program define _undid_mata
    version 16

    // Nothing to do if this version has already been compiled
    capture mata: assert(und_version() == "3.0.0")
    if _rc == 0 exit

    capture mata: mata drop und_*()
    local matastrict = c(matastrict)
    local matalnum = c(matalnum)
    quietly mata: mata set matastrict on
    quietly mata: mata set matalnum off

    // In this order: a file uses structures that are defined in the files before it
    capture noisily {
        foreach part in helpers periods stage_one first_stage stage_two inference common_adoption ///
                        staggered_adoption stage_three plot {
            quietly findfile undid_`part'.mata
            quietly run `"`r(fn)'"'
        }
    }
    local rc = _rc
    quietly mata: mata set matastrict `matastrict'
    quietly mata: mata set matalnum `matalnum'
    if `rc' {
        capture mata: mata drop und_version()
        display as error "the Mata code of undid could not be loaded; reinstall the package"
        exit `rc'
    }
end
