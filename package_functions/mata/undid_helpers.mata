/*------------------------------------*/
/*undid_helpers.mata*/
/*written by Eric Jamieson */
/*------------------------------------*/

// Messages, lists, matching, and CSV files. All functions and structures of the package start with
// und_, as Mata has one common list of names. A missing value (.) is an estimate that does not
// exist, which is NA in the CSV files.

version 16
mata:

// ---------------------------------------------------------------------------------------- //
// ---------------------------------- Messages and lists ----------------------------------- //
// ---------------------------------------------------------------------------------------- //

void und_error(string scalar text)
{
    // Stop with an error message, which the tests read from und_last_error
    external string scalar und_last_error
    und_last_error = text
    errprintf("Error: %s\n", text)
    exit(198)
}

void und_warn(string scalar text)
{
    // Show a warning, and remember it for the tests
    external string colvector und_warnings
    und_warnings = und_warnings \ text
    printf("{err}{p 0 9 2}Warning: %s{p_end}\n", text)
}

void und_start()
{
    // Every command starts with an empty list of warnings
    external string colvector und_warnings
    external string scalar und_last_error
    und_warnings = J(0, 1, "")
    und_last_error = ""
}

string scalar und_join(string matrix items, | string scalar separator)
{
    if (args() < 2) separator = ", "
    if (length(items) == 0) return("")
    return(invtokens((rows(items) == 1 ? items : items'), separator))
}

string scalar und_first_few(string colvector items, real scalar n)
{
    // The first n items, and how many more there are
    if (rows(items) <= n) return(und_join(items))
    return(und_join(items[|1 \ n|]) + ", and " + strofreal(rows(items) - n) + " more")
}

string colvector und_tokens(string scalar text)
{
    // The elements of a list. An element with spaces is in quotes, simple or compound.
    string rowvector v
    real scalar i
    v = tokens(text)
    for (i = 1; i <= cols(v); i++) {
        if (substr(v[i], 1, 1) == char(34)) v[i] = substr(v[i], 2, strlen(v[i]) - 2)
        else if (substr(v[i], 1, 2) == char(96) + char(34)) v[i] = substr(v[i], 3, strlen(v[i]) - 4)
        v[i] = strtrim(v[i])
    }
    return(v')
}

string colvector und_names(string scalar text, string colvector known)
{
    // A list of names. Text in quotes is one name if it is one of the known names, such as "New York",
    // and otherwise several names separated by spaces, such as "71 58".
    string colvector items, names
    real scalar i
    items = und_tokens(text)
    names = J(0, 1, "")
    for (i = 1; i <= rows(items); i++) {
        if (anyof(known, items[i])) names = names \ items[i]
        else if (strpos(items[i], char(34))) names = names \ und_names(items[i], known)
        else names = names \ tokens(items[i])'
    }
    return(names)
}

string scalar und_option(string scalar name, string scalar default_value, string rowvector options)
{
    // The value of an option that is one of several words, from the local macro with its name
    string scalar value
    value = strlower(strtrim(subinstr(st_local(name), char(34), "")))
    if (value == "") value = default_value
    if (!anyof(options, value)) und_error(name + " must be one of: " + und_join(options) + ".")
    return(value)
}

real scalar und_flag(string scalar name)
{
    // The value of an option that is 0 (false) or 1 (true)
    real scalar value
    value = strtoreal(st_local(name))
    if (value != 0 & value != 1) und_error(name + " must be set to 0 (false) or to 1 (true).")
    return(value)
}

// ---------------------------------------------------------------------------------------- //
// ------------------------------- Matching and selecting ---------------------------------- //
// ---------------------------------------------------------------------------------------- //

real colvector und_which(real colvector condition)
{
    // The rows in which a condition (0 or 1) holds
    if (!any(condition)) return(J(0, 1, .))
    return(selectindex(condition))
}

real colvector und_codes(transmorphic matrix x)
{
    // Numbers for the distinct rows of x, in sorted order
    real colvector o, codes
    transmorphic matrix sorted
    real scalar n
    n = rows(x)
    if (n == 0) return(J(0, 1, .))
    if (n == 1) return(1)
    o = order(x, 1..cols(x))
    sorted = x[o, .]
    codes = J(n, 1, .)
    codes[o] = runningsum(1 \ (rowsum(sorted[|2, 1 \ n, .|] :!= sorted[|1, 1 \ n - 1, .|]) :> 0))
    return(codes)
}

real colvector und_match(transmorphic matrix x, transmorphic matrix table)
{
    // For every row of x, the first row of the table that is equal to it (0 if there is none)
    real colvector codes, position
    real scalar i, n
    n = rows(x)
    if (n == 0) return(J(0, 1, .))
    if (rows(table) == 0) return(J(n, 1, 0))
    codes = und_codes(x \ table)
    position = J(max(codes), 1, 0)
    for (i = rows(table); i >= 1; i--) position[codes[n + i]] = i
    // (The second subscript matters if there is one distinct row: Mata takes a 1 x 1 vector for a row.)
    return(position[codes[|1 \ n|], 1])
}

real colvector und_first_rows(transmorphic matrix x)
{
    // The rows of x that are not equal to an earlier row
    real matrix sorted
    real colvector first
    real scalar n
    n = rows(x)
    if (n < 2) return(J(n, 1, 1))
    sorted = sort((und_codes(x), (1::n)), (1, 2))
    first = 1 \ (sorted[|2, 1 \ n, 1|] :!= sorted[|1, 1 \ n - 1, 1|])
    return(sort(select(sorted[., 2], first), 1))
}

transmorphic matrix und_unique(transmorphic matrix x)
{
    // The distinct rows of x, in the order in which they first appear
    if (rows(x) < 2) return(x)
    return(x[und_first_rows(x), .])
}

real matrix und_indicators(real colvector group, real scalar n_groups)
{
    // One column per group, with a 1 in the rows of that group
    return(J(1, n_groups, group) :== (1..n_groups))
}

real matrix und_sums_by(real matrix values, real colvector group, real scalar n_groups)
{
    // The sums of the values in every group, numbered 1 to n_groups
    real matrix sums, info
    real colvector o
    sums = J(n_groups, cols(values), 0)
    if (rows(values) == 0) return(sums)
    o = order((group, (1::rows(group))), (1, 2))
    info = panelsetup(group[o], 1)
    sums[group[o][info[., 1]], .] = panelsum(values[o, .], info)
    return(sums)
}

// ---------------------------------------------------------------------------------------- //
// --------------------------------------- CSV files --------------------------------------- //
// ---------------------------------------------------------------------------------------- //

struct und_csv {
    string scalar path
    string rowvector names        // the header
    string matrix values
}

struct und_csv scalar und_read_csv(string scalar path, string scalar frame)
{
    // Read a CSV file as text, using the frame with this name
    struct und_csv scalar csv
    string scalar current
    string matrix header
    real scalar rc, f
    if (!fileexists(path)) und_error("The file " + path + " could not be found.")
    f = fopen(path, "r")
    header = fget(f)
    fclose(f)
    if (rows(header) == 0) und_error("The file " + path + " is empty.")
    if (strpos(header, ";") & !strpos(header, ",")) {
        und_error("The file " + path + " has semicolons between the values instead of commas. Save it as a CSV file with commas.")
    }
    csv.path = path
    current = st_framecurrent()
    st_framecurrent(frame)
    rc = _stata("import delimited using " + char(96) + char(34) + path + char(34) + char(39) +
                ", clear varnames(1) stringcols(_all) case(preserve) delimiters(" + char(34) + "," + char(34) +
                ") encoding(utf-8)", 1)
    if (rc == 0) {
        csv.names = st_nvar() ? st_varname(1..st_nvar()) : J(1, 0, "")
        csv.values = st_nvar() ? strtrim(st_sdata(., .)) : J(0, 0, "")
        // Spreadsheet programs can add empty rows
        if (rows(csv.values)) csv.values = select(csv.values, rowsum(csv.values :!= "") :> 0)
    }
    st_framecurrent(current)
    if (rc) und_error("The file " + path + " could not be read.")
    if (any(strpos(csv.values, uchar(65533))) | any(ustrinvalidcnt(csv.values))) {
        und_error("The file " + path + " is not saved as UTF-8, so its accents cannot be read. In Excel, save it as CSV UTF-8.")
    }
    return(csv)
}

real scalar und_has_column(struct und_csv scalar csv, string scalar name)
{
    return(anyof(csv.names, name))
}

string colvector und_column(struct und_csv scalar csv, string scalar name)
{
    // A column as text, or empty text if the file does not have it
    if (!und_has_column(csv, name)) return(J(rows(csv.values), 1, ""))
    return(csv.values[., selectindex(csv.names :== name)[1]])
}

real colvector und_number_column(struct und_csv scalar csv, string scalar name)
{
    // A column as numbers. NA (R) and missing (Julia) are missing values.
    string colvector text
    real colvector number, wrong
    text = und_column(csv, name)
    number = strtoreal(text)
    wrong = und_which((number :>= .) :& (text :!= "") :& (text :!= ".") :& (text :!= "NA") :& (text :!= "NaN") :& (text :!= "missing"))
    if (rows(wrong)) und_error("The column " + name + " of " + csv.path + " has a value that is not a number: " + text[wrong[1]])
    return(number)
}

string matrix und_numbers(real matrix values)
{
    // Numbers as text with all of their digits
    string matrix text
    real scalar i, j
    text = strofreal(values, "%24.17g")
    if (hasmissing(values)) {
        for (j = 1; j <= cols(values); j++) {
            for (i = 1; i <= rows(values); i++) if (values[i, j] >= .) text[i, j] = "NA"
        }
    }
    return(text)
}

void und_write_csv(string scalar path, string rowvector names, string matrix values)
{
    string matrix all
    string colvector lines
    real scalar f, i, j
    string scalar q
    q = char(34)
    all = names \ values
    for (j = 1; j <= cols(all); j++) {
        // Text with a comma or a quote has to be in quotes
        if (any(strpos(all[., j], ",") :| strpos(all[., j], q))) {
            for (i = 1; i <= rows(all); i++) {
                if (strpos(all[i, j], ",") | strpos(all[i, j], q)) all[i, j] = q + subinstr(all[i, j], q, q + q) + q
            }
        }
        lines = (j == 1 ? all[., 1] : lines :+ "," :+ all[., j])
    }
    unlink(path)
    f = _fopen(path, "w")
    if (f < 0) und_error("The file " + path + " could not be written. Check that the folder exists and that the file is not open.")
    for (i = 1; i <= rows(lines); i++) fput(f, lines[i])
    fclose(f)
}

string scalar und_output_path(string scalar folder, string scalar filename)
{
    // The full path of a new file. The default folder is Stata's folder for temporary files.
    string scalar path
    if (substr(filename, -4, .) != ".csv") und_error("The filename must end in .csv.")
    path = subinstr((folder == "" ? st_global("c(tmpdir)") : folder), "\", "/")
    while (strlen(path) > 1 & substr(path, -1, 1) == "/") path = substr(path, 1, strlen(path) - 1)
    if (!direxists(path)) und_error("The folder " + path + " does not exist.")
    return(path + "/" + filename)
}

void und_saved(string scalar filename, string scalar path)
{
    printf("{res}%s saved to: %s\n", filename, st_global("c(os)") == "Windows" ? subinstr(path, "/", "\") : path)
}

end
