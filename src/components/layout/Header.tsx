import Link from "next/link";
import {
  Home,
  Users,
  Building,
  ShoppingCart,
  DollarSign,
  FileText,
  Settings,
  PanelLeft,
  Package,
  ArrowRightLeft,
} from "lucide-react";
import {
  Sheet,
  SheetContent,
  SheetTrigger,
} from "@/components/ui/sheet";
import { Button } from "@/components/ui/button";
import UserNav from "./UserNav";
import { createClient } from "@/lib/supabase/server";

export default async function Header() {
    const supabase = createClient();
    const { data: { user } } = await supabase.auth.getUser();

  return (
    <header className="sticky top-0 z-30 flex h-14 items-center gap-4 border-b bg-background px-4 sm:static sm:h-auto sm:border-0 sm:bg-transparent sm:px-6">
      <Sheet>
        <SheetTrigger asChild>
          <Button size="icon" variant="outline" className="sm:hidden">
            <PanelLeft className="h-5 w-5" />
            <span className="sr-only">Toggle Menu</span>
          </Button>
        </SheetTrigger>
        <SheetContent side="left" className="sm:max-w-xs">
          <nav className="grid gap-6 text-lg font-medium">
            <Link
              href="#"
              className="group flex h-10 w-10 shrink-0 items-center justify-center gap-2 rounded-full bg-primary text-lg font-semibold text-primary-foreground md:text-base"
            >
              <Package className="h-5 w-5 transition-all group-hover:scale-110" />
              <span className="sr-only">Lineone</span>
            </Link>
            <Link href="/dashboard" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <Home className="h-5 w-5" />
              Dashboard
            </Link>
             <Link href="/transactions" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <ArrowRightLeft className="h-5 w-5" />
              Transactions
            </Link>
            <Link href="/vendors" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <Building className="h-5 w-5" />
              Vendors
            </Link>
            <Link href="/clients" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <Users className="h-5 w-5" />
              Clients
            </Link>
            <Link href="/purchases" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <ShoppingCart className="h-5 w-5" />
              Purchases
            </Link>
            <Link href="/sales" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <DollarSign className="h-5 w-5" />
              Sales
            </Link>
            <Link href="/reports" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <FileText className="h-5 w-5" />
              Reports
            </Link>
            <Link href="/settings" className="flex items-center gap-4 px-2.5 text-muted-foreground hover:text-foreground">
              <Settings className="h-5 w-5" />
              Settings
            </Link>
          </nav>
        </SheetContent>
      </Sheet>
      <div className="relative ml-auto flex-1 md:grow-0">
        {/* Breadcrumbs or search could go here */}
      </div>
      <UserNav user={user} />
    </header>
  );
}
