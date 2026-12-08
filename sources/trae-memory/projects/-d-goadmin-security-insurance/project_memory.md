## Hard Constraints
- System hidden danger types are only: no hidden danger, not applicable, general hidden danger, major hidden danger
- Minor and general hidden dangers are merged into general hidden danger, and their quantities are summed
- Major and critical hidden dangers are merged into major hidden danger, and their quantities are summed
- Danger hidden danger related fields and statistics are removed
- "Key hidden danger" is uniformly renamed to "major hidden danger"

## Engineering Conventions
- Hidden danger type labels use VALUE_TYPE_LABEL mapping: minor/general → general hidden danger, major/critical → major hidden danger
- Hidden danger tag colors use VALUE_TYPE_TAG mapping: minor/general → warning (orange), major/critical → danger (red)
- "Household service enterprises" statistics use serveStatus = "visited"
- Insurance policy list API must use real-time JOIN with potentialRiskRecord table to count hidden dangers, instead of relying on pre-stats in potentialRiskEvaluate table

## Lessons Learned
- Using NormalRisk=0 && ImportantRisk=0 to judge rectified enterprises is misleading, as it includes enterprises with no hidden dangers from the start
- serveStatus field values in the database do not include "served", need to use actual existing values like "visited"
- potentialRiskEvaluate table's pre-statistical fields (NormalRisk, ImportantRisk) become outdated when hidden danger records are added/modified/deleted