xmlport 50011 "HQ Margin Approval Response"
{
    Caption = 'HQ Margin Approval MarginApproval';
    DefaultNamespace = 'urn:microsoft-dynamics-nav/MarAppResp';
    Direction = Both;
    Format = Xml;
    FormatEvaluate = Xml;
    UseDefaultNamespace = true;
    schema
    {
        textelement(root)
        {
            tableelement(MarginApproval; "Margin Approval")
            {
                XmlName = 'response';
                MinOccurs = Once;
                MaxOccurs = Unbounded;
                UseTemporary = true;
                fieldelement(EntryNo; MarginApproval."Entry No.")
                {
                    MinOccurs = Once;
                    MaxOccurs = Once;
                }
                
                  fieldelement(IsApproved; MarginApproval.IsApproved)
                {
                    XmlName = 'Is_Approved';
                    MinOccurs = Once;
                    MaxOccurs = Once;
//OnAfterAssignVariable()
                    trigger OnAfterAssignField()
                    begin
                        MarginApproval.requeststatusDT := CurrentDateTime;
                        case UpperCase(MarginApproval.IsApproved) of
                            'C':
                                MarginApproval.Status := MarginApproval.Status::WaitingComment;
                            'REJECTED':
                                begin
                                    MarginApproval.Status := MarginApproval.Status::Rejected;
                                    MarginApproval.requeststatus := MarginApproval.requeststatus::RejectedPrice;
                                end;
                            'APPROVED':
                                begin
                                    MarginApproval.Status := MarginApproval.Status::Approved;
                                    MarginApproval.requeststatus := MarginApproval.requeststatus::closed;

                                end;
                        end;
                    end;

                }
                fieldelement(Approver; MarginApproval."Approved/Rejected by")
                {
                    MinOccurs = Once;
                    MaxOccurs = Once;
                    FieldValidate = No;
                }
                fieldelement(Comment; MarginApproval."Approver Comment")
                {
                    XmlName = 'Comment';
                    MinOccurs = Zero;
                    FieldValidate = No;
                    MaxOccurs = Once;
                }

            }
        }

    }



    procedure ProcessData()
    var
        MarginApp: Record "Margin Approval";
        ZGT: Codeunit "ZyXEL General Tools";
        CurrDT: DateTime;
        ReceivedComment: Text;
        CrLf: Text[2];
    begin
        CurrDT := CurrentDateTime;
        CrLf[1] := 13;
        CrLf[2] := 10;

        if MarginApproval.FindSet() then
            repeat
                MarginApp.get(MarginApproval."Entry No.");
                MarginApp.Validate(Status, MarginApproval.Status);
                MarginApp."Approved/Rejected by" := MarginApproval."Approved/Rejected by";
                if MarginApproval."Approver Comment" <> '' then
                    MarginApp."Approver Comment" := CopyStr(MarginApproval."Approver Comment", 1, 250);

                MarginApp.requeststatusDT := CurrentDateTime;
                MarginApp.Status := MarginApproval.Status;
                MarginApp.requeststatus := MarginApproval.requeststatus;
                MarginApp.IsApproved := MarginApproval.IsApproved;
                MarginApp.Modify(true);
                Case MarginApp.Status OF
                    MarginApp.Status::Approved:
                        MarginApp.Setapprovedpricebookline(MarginApp);
                        MarginApp.Status::Rejected:
                        MarginApp.SetRejectedpricebookline(MarginApp);
                end;


            until MarginApproval.Next() = 0;
    end;
}
