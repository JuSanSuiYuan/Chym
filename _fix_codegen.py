"""Fix chym-codegen-x64.nasm:
1. Move is_alpha/is_alnum/is_digit after check_keyword (before chym_parser)
2. Convert parse_number/parse_identifier/check_keyword to local labels
3. Update call references accordingly
"""
import pathlib

f = pathlib.Path(r"D:\Project\chym\compiler\chym-codegen-x64.nasm")
lines = f.read_text(encoding="utf-8").splitlines(keepends=True)

# Step 1: Extract is_alpha block (lines 699-748, 0-indexed 698-747)
# Find exact line numbers
is_alpha_start = None
is_digit_end = None
check_keyword_start = None
chym_parser_line = None

for i, line in enumerate(lines):
    stripped = line.strip()
    if stripped == "is_alpha:" and is_alpha_start is None:
        is_alpha_start = i
    if stripped == "is_digit:" :
        pass  # track later
    if stripped == "check_keyword:" and check_keyword_start is None:
        check_keyword_start = i
    if stripped.startswith("chym_parser:") and chym_parser_line is None:
        chym_parser_line = i

# is_digit ends at its last line (find ".not_digit:" then "ret")
# Find the end of is_digit block
is_digit_start = None
for i, line in enumerate(lines):
    if line.strip() == "is_digit:":
        is_digit_start = i
        break

# Find where is_digit block ends (line after the final ret after .not_digit)
is_digit_block_end = is_digit_start
found_not_digit = False
for i in range(is_digit_start, len(lines)):
    if ".not_digit:" in lines[i]:
        found_not_digit = True
    if found_not_digit and lines[i].strip() == "ret":
        is_digit_block_end = i + 1
        break

# Also find where the blank line + comment separator is before is_alpha
# (the ";; --- 字符分类函数 ---" comment)
helper_comment_start = is_alpha_start - 1
while helper_comment_start > 0 and lines[helper_comment_start].strip() == "":
    helper_comment_start -= 1
# The comment line itself
if lines[helper_comment_start].strip().startswith(";;"):
    helper_comment_start = helper_comment_start
else:
    helper_comment_start = is_alpha_start - 1

# Extract the helper block (comment + blank lines + is_alpha + is_alnum + is_digit)
helper_block = lines[helper_comment_start:is_digit_block_end]

# Find where to insert: after check_keyword block, before chym_parser
# check_keyword block ends where chym_parser comment starts
# Find blank lines before chym_parser
insert_point = chym_parser_line
while insert_point > 0 and lines[insert_point - 1].strip() == "":
    insert_point -= 1

# Remove the helper block from its original position
new_lines = lines[:helper_comment_start] + lines[is_digit_block_end:]

# Now adjust insert_point since we removed lines
removed_count = is_digit_block_end - helper_comment_start
adjusted_insert = insert_point - removed_count
# The insert_point was pointing to a non-blank line (chym_parser or comment before it)
# We want to insert before the blank lines before chym_parser
# Find the blank line separator
while adjusted_insert > 0 and new_lines[adjusted_insert - 1].strip() == "":
    adjusted_insert -= 1

# Insert helper block with blank line separators
insert_content = ["\n"] + helper_block + ["\n"]
new_lines = new_lines[:adjusted_insert] + insert_content + new_lines[adjusted_insert:]

# Step 2: Convert parse_number/parse_identifier/check_keyword to local labels
text = "".join(new_lines)

# Fix definitions
text = text.replace("\nparse_number:\n", "\n.parse_number:\n")
text = text.replace("\nparse_identifier:\n", "\n.parse_identifier:\n")
text = text.replace("\ncheck_keyword:\n", "\n.check_keyword:\n")

# Fix call references
text = text.replace("call parse_number", "call .parse_number")
text = text.replace("call parse_identifier", "call .parse_identifier")
text = text.replace("call check_keyword", "call .check_keyword")

f.write_text(text, encoding="utf-8")
print("Done!")
print(f"Moved {len(helper_block)} lines of helper functions")
