namespace ZyxelCore.ZyxelCore;

using Microsoft.Pricing.PriceList;

enumextension 50005 "Price status" extends "Price Status"
{
    
    value(50000; WaitingApproval)
    {
        Caption = 'Waiting Approval';
    }
     value(50001; RejectedApproval)
    {
        Caption = 'Rejected';
    }
     value(50002; SystemSkip)
    {
        Caption = 'Systemskip';
    }
}
