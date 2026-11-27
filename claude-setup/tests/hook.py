"""Run a settings helper module with its checkpoint() replaced, so a test can act mid-run.

    python3 -I hook.py MODULE.py STAGE=ACTION... -- ARG...

Each STAGE=ACTION pair acts every time the module reaches that checkpoint stage:

    run:FILE   execute the Python file FILE, with `call` set to how many times this stage has
               been reached (1 on the first), so the file can act once or every time
    stop       end the process at once, as a crash would (exit 9, no clean-up)
    wait:FILE  block until FILE exists, for at most a minute (then exit 8)

Every stage the module reaches, acted on or not, is appended as one line to $TEST_TMP/calls.
This file is test-only: the shipped helpers never import it and never read the environment.
"""
import importlib.util
import os
import runpy
import sys
import time

# Importing the module under test must not leave __pycache__ in the checkout.
sys.dont_write_bytecode = True


def parse(args):
    if "--" not in args:
        sys.exit("usage: hook.py MODULE.py STAGE=ACTION... -- ARG...")
    split = args.index("--")
    module_path, pairs, argv = args[0], args[1:split], args[split + 1:]
    actions = {}
    for pair in pairs:
        stage, _, action = pair.partition("=")
        actions[stage] = action
    return module_path, actions, argv


def main():
    module_path, actions, argv = parse(sys.argv[1:])
    spec = importlib.util.spec_from_file_location("helper_under_test", module_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    counts = {}
    calls_log = os.path.join(os.environ["TEST_TMP"], "calls")

    def checkpoint(stage):
        counts[stage] = counts.get(stage, 0) + 1
        with open(calls_log, "a", encoding="utf-8") as f:
            f.write(stage + "\n")
        action = actions.get(stage, "")
        if action.startswith("run:"):
            runpy.run_path(action[4:], init_globals={"call": counts[stage]})
        elif action == "stop":
            sys.stdout.flush()
            os._exit(9)
        elif action.startswith("wait:"):
            deadline = time.monotonic() + 60
            while not os.path.exists(action[5:]):
                if time.monotonic() > deadline:
                    os._exit(8)
                time.sleep(0.05)

    module.checkpoint = checkpoint
    sys.exit(module.main(argv))


if __name__ == "__main__":
    main()
