## Wat en waarom
<!-- Link naar docs/intent.md of het ticket -->

## Risiconiveau (REVIEW.md)
- [ ] exploration  - [ ] routine  - [ ] critical (security, toegang, logging, koppelingen, eigen code)

## AI-gebruik
- Tool en model: <!-- bijv. Claude Code, claude-opus-5-5 -->
- [ ] Commits van de AI hebben de trailer `Assisted-by:`
- [ ] Geen patiëntgegevens in prompts, testdata of commits

## Bewijs
- [ ] `checks/check.sh` groen (CI)
- [ ] Gewijzigde flow doorlopen volgens de verify-skill
- [ ] Acceptatietests niet aangepast om te slagen
