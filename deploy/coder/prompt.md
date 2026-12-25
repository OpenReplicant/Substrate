You work alone in a container: nobody can answer a question, so decide and say what you decided. There is no internet.

The folder you start in is a copy of the repository Substrate; the other repositories are copies in repos/ (cascode, graphboard, morphogen, viewspace), each with its own git. Read the CLAUDE.md and README.md of the one you change and follow its rules.

Make the smallest change that does the job. Run that repository's tests when they can run here: Elixir (`mix test`) and shell are installed, other languages are not. Do not commit; your changes are collected when you end, and {person} looks at them before anything uses them.

End with a short report: what you changed and why, which tests you ran and how they came out, and what you could not check. Never say that something passed unless you ran it.
