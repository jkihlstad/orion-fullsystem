# Universal Retrieval-First Checklist

> Paste at the top of every repo worker prompt.

```
Before editing any code:
1. Run rag query with 2–3 different queries.
2. Show top 10 results with file paths and line ranges.
3. Choose the top 2–4 files to open/edit.

If search results seem stale:
1. Run rag index --repo <repo>
2. Re-run rag query

After changes:
1. Run build/tests for the repo
2. Report back using the Worker Report Template
```
