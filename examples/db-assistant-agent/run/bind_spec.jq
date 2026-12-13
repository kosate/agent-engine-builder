# jq -j -f run/bind_spec.jq configured-spec.json > bind_spec.sql
# Compact JSON has no literal newlines. Small Unicode slices fit SQLcl lines
# and Oracle string literals even after escaping embedded apostrophes.
if .component_type != "Flow" or .id != "db-assistant-v1" then
  error("Expected the DB Assistant Flow")
elif any(.. | strings; startswith("YOUR_") or contains("example.invalid")) then
  error("Replace the tool schema, provider endpoint, model and credential placeholders")
else
  tojson as $json |
  "WHENEVER SQLERROR EXIT FAILURE ROLLBACK\nSET DEFINE OFF\nSET ESCAPE OFF\nVARIABLE spec CLOB\nBEGIN\n  DBMS_LOB.CREATETEMPORARY(:spec, TRUE, DBMS_LOB.SESSION);\n",
  (range(0; $json|length; 400) as $offset |
    ($json[$offset:$offset+400] | gsub("'"; "''")) as $part |
    "  DBMS_LOB.APPEND(:spec, TO_CLOB('\($part)'));\n"),
  "END;\n/\n"
end
