# Shared by the suites that check Python runs isolated (KI-09).
#
# plant_python DIR: put a sitecustomize.py in DIR/plant that creates DIR/HIJACKED when Python imports
# it. Python without -I reads PYTHONPATH and imports it at startup, whatever the program imports
# itself. The marker path reaches Python as data, through the environment, never inside its source.
# Fails unless unisolated Python really does import it, so the fixture carries the property.
plant_python() {
  mkdir -p "$1/plant"
  printf 'import os\nopen(os.environ["PLANT_MARKER"], "w").close()\n' > "$1/plant/sitecustomize.py"
  export PLANT_MARKER="$1/HIJACKED"
  PYTHONPATH="$1/plant" python3 -c pass && [ -e "$1/HIJACKED" ] && rm "$1/HIJACKED"
}
