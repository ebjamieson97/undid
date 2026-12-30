// certify.do: runs all certification scripts of undid. Start it from the folder tests:
//     do certify.do
// It stops at the first failure, and ends with "all tests passed" otherwise.

foreach script in test_reference test_stage_one test_stage_two test_stage_three test_plot {
    display _newline as text "=== `script'.do"
    quietly do `script'.do
}
display _newline as result "all tests passed"
