import {
    Card,
    CardContent,
    CardDescription,
    CardHeader,
    CardTitle,
  } from "@/components/ui/card"
  
  export default function ReportsPage() {
    return (
      <div className="flex flex-1 items-center justify-center rounded-lg border border-dashed shadow-sm">
        <div className="flex flex-col items-center gap-1 text-center">
          <h3 className="text-2xl font-bold tracking-tight">
            Reports Coming Soon
          </h3>
          <p className="text-sm text-muted-foreground">
            This section will contain detailed reports with date filters and CSV exports.
          </p>
        </div>
      </div>
    )
  }
  