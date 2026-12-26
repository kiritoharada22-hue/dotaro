# Flows
```mermaid
flowchart TD
 A[Open app] --> T[Today]
 T --> N[+ Add] --> K{Schedule, Deadline or Routine} --> F[Title and time] --> S[Save] --> R[Schedule reminders and update widget] --> T
 P[Notification] -->|Done| U[Mark done, cancel reminders]
 P -->|Snooze| Z[Remind later]
 P -->|Tap| D[Item detail]
 W[Widget tap] --> T
```
# UI/UX
- Tabs: Today, Calendar (v2), All, Settings. One + button.
- Today answers "what is next?": a time line of the day, then deadlines, then routines.
- Colour means type: blue schedule, red-orange deadline, green routine. Always add a text label too.
- Ask only title and time; hide the rest under "More".
- Swipe right for done, left for snooze, with Undo.
- Empty state: "Nothing today. Add your first item."
- Touch targets at least 44 pt; support large text.
