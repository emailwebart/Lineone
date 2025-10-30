"use client"

import {
  Drawer,
  DrawerContent,
  DrawerDescription,
  DrawerHeader,
  DrawerTitle,
  DrawerTrigger,
  DrawerFooter,
  DrawerClose
} from "@/components/ui/drawer"
import { Button } from "@/components/ui/button"
import { ScrollArea } from "@/components/ui/scroll-area"
import { createClient } from "@/lib/supabase/client"
import { useState, useEffect } from "react"
import { SaleAllocationDetails } from "@/lib/types"
import { Skeleton } from "@/components/ui/skeleton"
import { Badge } from "@/components/ui/badge"

interface SaleDetailsDrawerProps {
    saleId: string;
    trigger: React.ReactNode;
}

const currencyFormatter = (amount: number, currency: string) =>
  new Intl.NumberFormat("en-US", { style: "currency", currency }).format(amount);

const numberFormatter = (amount: number) =>
  new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 }).format(amount);

export function SaleDetailsDrawer({ saleId, trigger }: SaleDetailsDrawerProps) {
    const [allocations, setAllocations] = useState<SaleAllocationDetails[]>([]);
    const [loading, setLoading] = useState(false);
    const [error, setError] = useState<string | null>(null);

    async function fetchAllocations() {
        setLoading(true);
        setError(null);
        const supabase = createClient();
        const { data, error } = await supabase
            .from('sale_allocations')
            .select(`
                *,
                minute_pools (
                    id,
                    created_at,
                    purchases (
                        deal_date,
                        rate_per_min,
                        currency_code,
                        vendors ( name )
                    )
                )
            `)
            .eq('sale_id', saleId);
        
        if (error) {
            setError(error.message);
        } else {
            setAllocations(data as SaleAllocationDetails[]);
        }
        setLoading(false);
    }

    return (
        <Drawer>
            <DrawerTrigger asChild onClick={fetchAllocations}>{trigger}</DrawerTrigger>
            <DrawerContent>
                <div className="mx-auto w-full max-w-2xl">
                    <DrawerHeader>
                        <DrawerTitle>Sale Allocation Details</DrawerTitle>
                        <DrawerDescription>Shows how this sale was allocated across purchase pools (FIFO).</DrawerDescription>
                    </DrawerHeader>
                    <div className="p-4 pb-0">
                        <ScrollArea className="h-[40vh]">
                            {loading && <AllocationSkeleton />}
                            {error && <p className="text-red-500 text-center">{error}</p>}
                            {!loading && !error && allocations.length === 0 && <p className="text-muted-foreground text-center">No allocations found for this sale.</p>}
                            {!loading && !error && allocations.length > 0 && (
                                <div className="space-y-4">
                                    {allocations.map(alloc => (
                                        <div key={alloc.id} className="p-4 border rounded-lg">
                                            <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                                                <div>
                                                    <h4 className="font-semibold">Minutes Allocated</h4>
                                                    <p>{numberFormatter(alloc.minutes_allocated)}</p>
                                                </div>
                                                <div>
                                                    <h4 className="font-semibold">From Vendor</h4>
                                                    <p>{alloc.minute_pools?.purchases?.vendors?.name || 'N/A'}</p>
                                                </div>
                                                <div>
                                                    <h4 className="font-semibold">Purchase Date</h4>
                                                    <p>{alloc.minute_pools?.purchases?.deal_date ? new Date(alloc.minute_pools.purchases.deal_date).toLocaleDateString() : 'N/A'}</p>
                                                </div>
                                                <div>
                                                    <h4 className="font-semibold">Cost per Minute</h4>
                                                    <p>{alloc.minute_pools?.purchases ? currencyFormatter(alloc.minute_pools.purchases.rate_per_min, alloc.minute_pools.purchases.currency_code) : 'N/A'}</p>
                                                </div>
                                            </div>
                                        </div>
                                    ))}
                                </div>
                            )}
                        </ScrollArea>
                    </div>
                    <DrawerFooter>
                        <DrawerClose asChild>
                        <Button variant="outline">Close</Button>
                        </DrawerClose>
                    </DrawerFooter>
                </div>
            </DrawerContent>
        </Drawer>
    )
}


function AllocationSkeleton() {
    return (
        <div className="space-y-4">
            <Skeleton className="h-24 w-full" />
            <Skeleton className="h-24 w-full" />
            <Skeleton className="h-24 w-full" />
        </div>
    )
}
