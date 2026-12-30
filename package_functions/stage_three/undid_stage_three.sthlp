{smcl}
{help undid_stage_three:undid_stage_three}
{hline}

{title:undid_stage_three}

{pstd}
Computes UN-DID results by taking in all filled diff df and trends data CSV files and using them to compute 
sub-aggregate and aggregate ATTs along with standard errors and p-values. Based on 
Karim, Webb, Austin & Strumpf (2026) {browse "https://arxiv.org/abs/2403.15910"}.
{p_end}

{title:Command Description}

{phang}
{cmd:undid_stage_three} is the final stage of the UN-DID estimation procedure. It reads the 
files from stage two and computes treatment effects at various levels 
of aggregation, provides standard errors using heteroskedasticity-consistent covariance matrix 
estimators (HC0-HC4), implements jackknife standard errors for cluster-robust inference, and 
performs randomization inference to compute RI-pvals.
{p_end}

{phang}
{bf:Staggered adoption.} For every treated silo r and every period t from its treatment on, ATT(r,t) 
is the change in the silo's outcome since the period before treatment, minus the average change of 
its control silos. The sub-aggregate ATTs chosen with {cmd:agg()} are averages of ATT(r,t)'s, and the 
aggregate ATT is an average of the sub-aggregate ATTs.
{p_end}

{phang}
{bf:Common adoption.} The aggregate ATT is the coefficient on the treatment indicator in a regression 
of the mean outcomes of every silo and period on silo and time fixed effects (Karim, Webb, Austin & 
Strumpf, 2026, Section 5.1). There are no sub-aggregate ATTs.
{p_end}

{title:Stored results}

{pstd}
{cmd:undid_stage_three} stores the following in {cmd:r()}:

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Scalars}{p_end}
{synopt:{cmd:r(att)}}aggregate ATT estimate{p_end}
{synopt:{cmd:r(se)}}standard error of aggregate ATT{p_end}
{synopt:{cmd:r(p)}}p-value from two-sided t-test{p_end}
{synopt:{cmd:r(jkse)}}jackknife standard error{p_end}
{synopt:{cmd:r(jkp)}}p-value from two-sided t-test using jkse{p_end}
{synopt:{cmd:r(rip)}}p-value from randomization inference{p_end}
{synopt:{cmd:r(nperm)}}number of permutations used{p_end}

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Macros}{p_end}
{synopt:{cmd:r(adoption)}}"staggered" or "common"{p_end}
{synopt:{cmd:r(agg)}, {cmd:r(weights)}, {cmd:r(implementation)}}the options used{p_end}
{synopt:{cmd:r(covariates)}}the covariates used{p_end}
{synopt:{cmd:r(period)}, {cmd:r(start_date)}, {cmd:r(end_date)}}period length and dates{p_end}

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Matrices}{p_end}
{synopt:{cmd:r(undid)}}sub-aggregate ATT results table{p_end}
{synopt:{cmd:r(att_rt)}}the ATT(r,t)'s (staggered adoption){p_end}
{synopt:{cmd:r(policies)}}the ATTs of the policies (policy options of {cmd:agg()}){p_end}

{title:Syntax}

{p 8 17 2}
{cmd:undid_stage_three}
{cmd:,}
{cmd:dir_path(}{it:string}{cmd:)}
{p_end}

{p 8 17 2}
[{cmd:agg(}{it:string}{cmd:)}
{cmd:weights(}{it:string}{cmd:)}
{cmd:covariates(}{it:integer}{cmd:)}
{cmd:notyet(}{it:integer}{cmd:)}
{cmd:nperm(}{it:integer}{cmd:)}
{cmd:verbose(}{it:integer}{cmd:)}
{cmd:seed(}{it:integer}{cmd:)}
{cmd:ri_kernel_cutoff(}{it:integer}{cmd:)}
{cmd:check_anon_size(}{it:integer}{cmd:)}
{cmd:hc(}{it:integer}{cmd:)}
{cmd:omit(}{it:string}{cmd:)}
{cmd:only(}{it:string}{cmd:)}
{cmd:implementation(}{it:string}{cmd:)}
{cmd:treated_policies(}{it:string}{cmd:)}
{cmd:combine_policies(}{it:integer}{cmd:)}
{cmd:policy_weighting(}{it:string}{cmd:)}]
{p_end}

{title:Parameters}

{synoptset 35 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Required}
{synopt:{opt dir_path(string)}}filepath to folder containing the CSV files from stage two{p_end}

{syntab:Aggregation and Weighting}
{synopt:{opt agg(string)}}sub-aggregate ATTs, see {it:Aggregation Methods} below (default: "cohort"){p_end}
{synopt:{opt weights(string)}}weighting scheme: "none", "diff", "att", or "both" (default: matches stage one specification){p_end}

{syntab:Policies (policy options of agg)}
{synopt:{opt treated_policies(string)}}every treated silo followed by its policy, e.g. {cmd:treated_policies(71 A 58 B)}{p_end}
{synopt:{opt combine_policies(integer)}}also compute a pooled ATT, the average of the ATTs of the policies: 1 = yes, 0 = no (default: 0){p_end}
{synopt:{opt policy_weighting(string)}}weights of the policies in the pooled ATT: "equal", "treated_obs" (numbers of treated observations), "treated_cells" (numbers of ATT(r,t)'s), or "treated_regions" (numbers of treated silos) (default: "equal"){p_end}

{syntab:Estimation Options}
{synopt:{opt covariates(integer)}}use covariate-adjusted estimates: 1 = yes, 0 = no (default: 0){p_end}
{synopt:{opt notyet(integer)}}also use silos that are treated later as controls before their treatment: 1 = yes, 0 = no (default: 0){p_end}
{synopt:{opt implementation(string)}}how covariates enter under staggered adoption: "blended" or "region" (default: the choice made in {help undid_diff}){p_end}
{synopt:{opt hc(integer)}}heteroskedasticity-consistent covariance matrix estimator: 0, 1, 2, 3, or 4 (default: 1){p_end}

{syntab:Silo Selection}
{synopt:{opt omit(string)}}space-separated list of silos to exclude from analysis{p_end}
{synopt:{opt only(string)}}space-separated list of silos to include in analysis (excludes all others){p_end}

{syntab:Randomization}
{synopt:{opt nperm(integer)}}number of permutations for randomization inference (default: 999); if there are fewer, all of them are used{p_end}
{synopt:{opt verbose(integer)}}display progress every N permutations; 0 disables progress messages (default: 500){p_end}
{synopt:{opt seed(integer)}}random seed for replication (default: 0){p_end}
{synopt:{opt ri_kernel_cutoff(integer)}}p-values are kernel-smoothed if fewer than this number of permutations are used; 0 for no smoothing (default: 99){p_end}

{syntab:Diagnostics}
{synopt:{opt check_anon_size(integer)}}display anonymization settings from stage two: 1 = yes, 0 = no (default: 0){p_end}
{synoptline}
{p2colreset}{...}

{title:Examples}

{pstd}
For more examples and sample data, please visit the GitHub repository:{p_end}
{pstd}
{browse "https://github.com/ebjamieson97/undid"}{p_end}

{pstd}
{bf:Basic example with cohort aggregation:}{p_end}

{phang2}{cmd:. undid_stage_three, dir_path("stage_two/")}{p_end}

{pstd}
{bf:Example with two policies:}{p_end}

{phang2}{cmd:. undid_stage_three, dir_path("stage_two/") agg("policy_cohort") ///}{p_end}
{phang2}{cmd:    treated_policies(71 A 58 A 64 B 59 B) combine_policies(1)}{p_end}

{title:Aggregation Methods}

{pstd}
The {cmd:agg()} option determines which sub-aggregate ATTs are calculated and consequently 
affects the calculation of the aggregate ATT. It has no effect under common adoption, except that 
the policy options give one ATT for each policy.

{synoptset 17 tabbed}{...}
{synopthdr:Aggregation Option}
{synoptline}
{synopt:{bf:cohort}}One sub-aggregate ATT for each treatment time (default).{p_end}

{synopt:{bf:region}}One for each treated silo.{p_end}

{synopt:{bf:simple}}One for each treatment time and period.{p_end}

{synopt:{bf:rgt}}One for each treated silo and period, i.e. the ATT(r,t)'s.{p_end}

{synopt:{bf:time}}One for each number of periods since treatment.{p_end}

{synopt:{bf:calendar}}One for each period.{p_end}

{synopt:{bf:policy}}None, but one ATT for each policy (see {cmd:treated_policies()}).{p_end}

{synopt:{bf:policy_cohort}, {bf:policy_gt}, {bf:policy_time}, {bf:policy_calendar}}One ATT for each 
policy, with the sub-aggregate ATTs of {bf:cohort}, {bf:simple}, {bf:time}, and {bf:calendar} within 
each policy.{p_end}
{synoptline}
{p2colreset}{...}

{title:Weighting Options}

{pstd}
The {cmd:weights()} option controls how observations are weighted when computing sub-aggregate 
and aggregate ATTs.

{synoptset 15 tabbed}{...}
{synopthdr:Weighting Option}
{synoptline}

{synopt:{bf:none}}No weighting.{p_end}

{synopt:{bf:diff}}The control silos of each ATT(r,t) are weighted by their numbers of observations.{p_end}

{synopt:{bf:att}}The ATT(r,t)'s are weighted by their numbers of treated observations, both within the 
sub-aggregate ATTs and in the aggregate ATT.{p_end}

{synopt:{bf:both}}Both {bf:diff} and {bf:att}.{p_end}

{synoptline}
{p2colreset}{...}

{pstd}
Under common adoption, every option other than {bf:none} weights by the number of observations of 
each silo and period.

{title:Jackknife Standard Errors}

{pstd}
The jackknife leaves out one silo at a time and recomputes all sub-aggregate and aggregate ATTs. The 
standard errors come from the variance of these estimates around their mean. They are only calculated if 
there are at least 2 control and 2 treated silos, also for each sub-aggregate ATT.

{pstd}
Results are stored in {cmd:r(jkse)} and {cmd:r(jkp)}.

{title:Randomization Inference}

{pstd}
{cmd:undid_stage_three} implements randomization inference following MacKinnon and Webb (2020) 
to compute p-values. See the paper here: {browse "https://www.sciencedirect.com/science/article/abs/pii/S0304407620301445"}

{pstd}
The procedure works as follows:

{phang}
1. Treatment times are randomly reassigned among silos {cmd:nperm} times, each time in a different 
way. If there are at most {cmd:nperm} other assignments, all of them are used.

{phang}
2. For each assignment, sub-aggregate and aggregate ATTs are recalculated.

{phang}
3. The p-value is the share of assignments (counting the actual one) with an estimate at least as 
large as the actual estimate in absolute value. It is kernel-smoothed if fewer than 
{cmd:ri_kernel_cutoff} permutations are used.

{pstd}
Randomization inference p-values are returned in {cmd:r(rip)} for the aggregate ATT and 
can be seen at the sub-aggregate level with {cmd:matrix list r(undid)}. Set {cmd:seed()} 
for reproducible results across runs.

{title:Package Author}

{pstd}
Eric Jamieson. Report bugs at: ericbrucejamieson@gmail.com or {browse "https://github.com/ebjamieson97/undid"}.
{p_end}

{title:Citations}

{pstd}
If you use {cmd:undid} in your research, please cite:{p_end}

{pstd}
Sunny Karim, Matthew D. Webb, Nichole Austin, and Erin Strumpf. "Difference-in-Differences 
with Unpoolable Data." {browse "https://arxiv.org/abs/2403.15910"}{p_end}

{pstd}
If you reference the randomization inference p-values in your work, please also cite:{p_end}

{pstd}
MacKinnon, James G., and Matthew D. Webb. "Randomization Inference for Difference-in-Differences 
with Few Treated Clusters." {browse "https://www.sciencedirect.com/science/article/abs/pii/S0304407620301445"}{p_end}

{pstd}
To cite the {cmd:undid} Stata package:{p_end}

{pstd}
Eric Jamieson (2026). undid: Difference-in-Differences with Unpoolable Data. 
Stata package version 3.0.0. {browse "https://github.com/ebjamieson97/undid"}{p_end}

{* undid_stage_three                                  }
{* written by Eric Jamieson                           }
{* version 3.0.0 2026-12-29                           }

{smcl}