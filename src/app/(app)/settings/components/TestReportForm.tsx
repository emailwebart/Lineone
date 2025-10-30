'use client';

import { useState } from 'react';
import { format } from 'date-fns';
import { Calendar as CalendarIcon } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { cn } from '@/lib/utils';
import { sendTestReport } from '@/lib/actions/settings';
import { useToast } from '@/hooks/use-toast';

export function TestReportForm() {
    const [date, setDate] = useState<Date | undefined>(new Date());
    const [loading, setLoading] = useState(false);
    const { toast } = useToast();

    const handleSubmit = async (event: React.FormEvent) => {
        event.preventDefault();
        if (!date) {
            toast({
                title: 'Error',
                description: 'Please select a date.',
                variant: 'destructive',
            });
            return;
        }

        setLoading(true);
        const reportDate = format(date, 'yyyy-MM-dd');
        const result = await sendTestReport(reportDate);

        if (result.error) {
            toast({
                title: 'Failed to Send Report',
                description: result.error,
                variant: 'destructive',
            });
        } else {
            toast({
                title: 'Report Sent',
                description: result.success,
            });
        }
        setLoading(false);
    };

    return (
        <form onSubmit={handleSubmit} className="flex items-center gap-2">
            <Popover>
                <PopoverTrigger asChild>
                    <Button
                        variant={'outline'}
                        className={cn(
                            'w-[240px] justify-start text-left font-normal',
                            !date && 'text-muted-foreground'
                        )}
                    >
                        <CalendarIcon className="mr-2 h-4 w-4" />
                        {date ? format(date, 'PPP') : <span>Pick a date</span>}
                    </Button>
                </PopoverTrigger>
                <PopoverContent className="w-auto p-0" align="start">
                    <Calendar
                        mode="single"
                        selected={date}
                        onSelect={setDate}
                        initialFocus
                    />
                </PopoverContent>
            </Popover>
            <Button type="submit" disabled={loading}>
                {loading ? 'Sending...' : 'Send Test Report'}
            </Button>
        </form>
    );
}
