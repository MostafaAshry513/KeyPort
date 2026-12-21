# The fixture's subject: one required read and no fallback. env_reads_check must report it as a defect when the step
# above maps nothing, which is the positive the self-test needs on every run rather than on a lucky tree.
import os

TOKEN = os.environ["GITHUB_TOKEN"]
