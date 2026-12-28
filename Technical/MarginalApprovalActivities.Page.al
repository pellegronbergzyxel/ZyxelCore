namespace ZyxelCore.ZyxelCore;

page 50036 "Marginal Approval Activities"
{
    ApplicationArea = Basic, Suite;
    Caption = 'Marginal Approval Activities';
    PageType = CardPart;
    RefreshOnActivate = true;

    layout
    {
        area(content)
        {
            cuegroup(Approvals)
            {
                ShowCaption = false;
                field(AwaitingComments; AwaitingCom(false))
                {
                    ApplicationArea = Basic, Suite;
                    Image = Calendar;
                    Caption = 'Awaiting Comments';
                    trigger OnDrillDown()
                    begin
                        AwaitingCom(true);
                    end;

                }



                field(rejectedprices; Rejectedprice(false))
                {
                    Caption = 'Rejected price margin';
                    ApplicationArea = Basic, Suite;
                    Image = Calendar;
                    //Style = Favorable;
                    trigger OnDrillDown()
                    begin
                        Rejectedprice(true);
                    end;

                }

            }
        }
    }

    actions
    {
        area(processing)
        {
            action(MarginalApprovals)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'All Marginal Approvals';
                Image = Log;

                trigger OnAction()
                var
                    MarginalApproval: record "Margin Approval";
                    MarginalApprovalPage: Page "Margin Approvals";

                begin

                    MarginalApprovalPage.Run();
                end;
            }
            action(MailCommentWaiting)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Mail Lines Waiting for Comment';
                Image = SendMail;
                ToolTip = 'Sends one mail to each user with their lines waiting for a comment, and one mail with all lines to the recipients of the User Approval Mail Code.';

                trigger OnAction()
                var
                    AmazonHelper: Codeunit AmazonHelper;
                    lText001: Label 'Mail all margin approval lines waiting for a comment?';
                begin
                    if not Confirm(lText001, false) then
                        exit;
                    AmazonHelper.mailCommentWaiting();
                end;
            }
            action(MailRejectedLines)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Mail Rejected Lines';
                Image = SendMail;
                ToolTip = 'Sends one mail to each user with their rejected lines not mailed before, and one mail with all those lines to the recipients of the Rejected Mail Code. The lines are marked as mailed.';

                trigger OnAction()
                var
                    AmazonHelper: Codeunit AmazonHelper;
                    lText001: Label 'Mail all rejected margin approval lines that have not been mailed before?';
                begin
                    if not Confirm(lText001, false) then
                        exit;
                    AmazonHelper.MailRejectedLine();
                end;
            }
        }
    }

    trigger OnOpenPage()
    begin

    end;

    procedure AwaitingCom(Show: Boolean): Integer
    var
        MarginalApproval: record "Margin Approval";
        MarginalApprovalPage: Page "Margin Approvals";

    begin
        MarginalApproval.setfilter(status, '%1', MarginalApproval.Status::WaitingComment);
        //MarginalApproval.setrange(requeststatus, MarginalApproval.requeststatus::SendPrice);
        //  MarginalApproval.setfilter("User Comment", '<>%1', '');
        if not Show then
            exit(MarginalApproval.count);
        MarginalApprovalPage.SetTableView(MarginalApproval);
        MarginalApprovalPage.Run();
    end;

    procedure Rejectedprice(Show: Boolean): Integer
    var
        MarginalApproval: record "Margin Approval";
        MarginalApprovalPage: Page "Margin Approvals";

    begin
        MarginalApproval.setrange(status, MarginalApproval.Status::Rejected);
        //    MarginalApproval.setrange(requeststatus, MarginalApproval.requeststatus::RejectedPrice);
        MarginalApproval.setfilter("User Comment", '<>%1', '');
        if not Show then
            exit(MarginalApproval.count);
        MarginalApprovalPage.SetTableView(MarginalApproval);
        MarginalApprovalPage.Run();
    end;

    var
}

