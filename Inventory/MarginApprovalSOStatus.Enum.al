namespace ZyxelCore.ZyxelCore;

enum 50007 MarginApprovalSOStatus
{
    Extensible = true;
       //OptionMembers = "Waiting for Margin Approval","Waiting for User Comment","Waiting for Approval",Approved,Rejected;
        //    OptionCaption = 'Waiting for Margin Approval,Waiting for User Comment,Waiting for Approval,Approved,Rejected';
         
    value(0; Inactive)
    {
        Caption = 'Inactive';
    }
    value(1; Waiting)
    {
        // For import pricelist or sales order before margin check
        Caption = 'Waiting';
    }
    value(2; New)
    {
        Caption = 'New';
        // this will send the margin request
    }
    value(3; WaitingRequest)
    {
        Caption = 'WaitingRequest';
    }
    value(4; WaitingComment)
    {
        // pricelist/saleslines is waiting on comment for approval
        Caption = 'WaitingCommnet';
    }
    value(5; ReadyComment)
    {
        // pricelist/saleslines is waiting on comment for approval
        Caption = 'WaitingCommnet';
    }
    value(6; WaitingApproval)
    {
        Caption = 'WaitingApproval';
    }
    value(7; Approved)
    {
        Caption = 'Approved';
    }
    value(8; Rejected)
    {
        Caption = 'Rejected';
    }
}
