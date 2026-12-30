/*------------------------------------*/
/*undid_stage_three*/
/*written by Eric Jamieson */
/*version 3.0.0 2026-12-29 */
/*------------------------------------*/
cap program drop undid_stage_three
program define undid_stage_three, rclass
    version 16
    syntax, dir_path(string) ///
            [agg(string) weights(string) covariates(int 0) notyet(int 0) ///
            nperm(int 999) verbose(int 500) seed(int 0) check_anon_size(int 0) hc(int 1) ///
            omit(string asis) only(string asis) ri_kernel_cutoff(real 99) implementation(string) ///
            treated_policies(string asis) combine_policies(int 0) policy_weighting(string)]

    if `seed' != 0 {
        set seed `seed'
    }

    // The computations are in undid_stage_three.mata, undid_common_adoption.mata and
    // undid_staggered_adoption.mata
    _undid_mata
    tempname frame table_matrix att_rt_matrix policy_matrix
    tempname agg_att agg_att_se agg_att_pval agg_att_jknife_se agg_att_jknife_pval ri_pval_aggregate
    local current_frame = c(frame)
    nobreak {
        quietly frame create `frame'
        capture noisily break mata: und_start(); und_stage_three("`frame'")
        local rc = _rc
        quietly frame change `current_frame'
        capture frame drop `frame'
    }
    if `rc' exit `rc'

    return local end_date "`end_date'"
    return local start_date "`start_date'"
    return local period "`period'"
    return local covariates "`covariates_used'"
    return local weights "`weights'"
    return local implementation "`implementation'"
    return local agg "`agg'"
    return local adoption "`adoption'"
    capture confirm matrix `att_rt_matrix'
    if _rc == 0 return matrix att_rt = `att_rt_matrix'
    capture confirm matrix `policy_matrix'
    if _rc == 0 return matrix policies = `policy_matrix'
    capture confirm matrix `table_matrix'
    if _rc == 0 return matrix undid = `table_matrix'
    return scalar perms = `perms'
    return scalar nperm = `perms'
    return scalar rip = `ri_pval_aggregate'
    return scalar jkp = `agg_att_jknife_pval'
    return scalar jkse = `agg_att_jknife_se'
    return scalar p = `agg_att_pval'
    return scalar se = `agg_att_se'
    return scalar att = `agg_att'
end

/*--------------------------------------*/
/* Change Log */
/*--------------------------------------*/
*3.0.0 - ATTs are averages of ATT(r,t)'s, common adoption uses the regression of UN-DID eq. 42, new aggregations (region, rgt, simple, cohort, calendar, and policy), implementation(region), faster jackknife and randomization inference that follow the paper, removed max_attempts
*2.0.2 - changed the default hc option to hc1 for alignment with stage 2 computations. also added one additional data check, as well as a computation method for some SE edge cases when n = 2
*2.0.1 - made the HCCME computation more efficient
*2.0.0 - added additional check for RI procedure, disallowed none aggregation for staggered adoption, added HCCME options via the hc arg, fixed issue with jackknife calculation, moved computation to Mata, changed use_pre_controls arg to notyet
*1.0.0 - created function
