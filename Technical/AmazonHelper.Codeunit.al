codeunit 50055 AmazonHelper
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        zyxelfilmgt: record "Zyxel File Management";
    begin
        CASE rec."Parameter String" OF

            'IMPORT':
                begin
                    MainProcessOrders('', true, '');
                end;
            'STATUS':
                begin
                    UpdateMainAmazonstatus();
                end;
            'DELETE':
                begin
                    RemoveOpenClosedRejectedAmazon();
                end;
            'AUTOREJECT':
                begin
                    checksalesheaderforautoreject();
                end;
            'MARGINCHECK':
                begin
                    MARGINCHECK();
                end;
            'PRICEAPPROVAL':
                begin
                    PRICEAPPROVAL();
                end;
            'ORDERAPPROVAL':
                begin
                    PRICEAPPROVAL();
                END;
            'MAILCOMMENT':
                begin
                    mailCommentWaiting();
                end;
            'MAILREJECTED':
                begin
                    MailRejectedLine();
                end;


        end;
    end;


    // AMAZON REST API >>

    procedure MainProcessOrders(Amazcode: code[10]; Full: Boolean; amazdocno: code[20])
    var
        jsonPayload: text;
        jsonarrayMain: JsonArray;
        jsonObjectMain: JsonObject;
        jsonTokenMain: JsonToken;
        jsonTokenorders: JsonToken;
        TokenOrder: JsonToken;
        TokenOrderObject: JsonObject;
        TokenValue: JsonToken;
        TokenValue2: JsonToken;
        TokenValue3: JsonToken;
        tokenarray: JsonArray;
        token: JsonToken;
        jsonObjectorders: Jsontoken;
        AmazonOrder: code[35];
        buyingParty: Code[10];
        sellingParty: Code[10];
        Custbill: code[20];
        CustSell: code[20];
        orderDetails: Jsontoken;
        temptoken: JsonToken;
        Salesheader: record "Sales Header";
        Salesline: record "Sales line";
        orderdate: date;
        deliveryWindow: text;
        lineno: integer;
        itemno: code[20];
        shipno: code[10];

        purchaseOrderState: text;
        Amazonsetup: record "Amazon Setup";
        shiptoadd: record "Ship-to Address";
        item: record Item;
        DD: integer;
        MM: integer;
        YYYY: integer;
        Shipdate: Date;
        amt: Decimal;
        itemblocked: Boolean;
        itemSalesblocked: Boolean;
    begin
        Amazonsetup.setrange(ActiveClient, true);
        if Amazcode <> '' then
            Amazonsetup.setrange(code, Amazcode);
        Amazonsetup.setrange(Apitype, ZyxelApitype::Amazon);
        if Amazonsetup.findset then
            repeat
                if GETAmazonOrder(jsonPayload, Amazonsetup.ZyxelPartyid, amazdocno) THEN BEGIN
                    if Amazcode <> '' then begin
                        IF jsonObjectMain.ReadFrom(jsonPayload) then begin
                            if jsonObjectMain.SelectToken('payload', TokenOrder) then begin

                                Clear(buyingParty);
                                Clear(AmazonOrder);
                                if TokenOrder.SelectToken('purchaseOrderNumber', TokenValue) then
                                    EVALUATE(AmazonORder, TokenValue.AsValue().AsText());
                                if TokenOrder.SelectToken('purchaseOrderState', TokenValue) then
                                    EVALUATE(purchaseOrderState, TokenValue.AsValue().AsText());
                                TokenOrderObject := TokenOrder.AsObject();
                                if TokenOrder.SelectToken('orderDetails', orderDetails) then
                                    if orderDetails.SelectToken('buyingParty', temptoken) then
                                        if temptoken.SelectToken('partyId', TokenValue) then
                                            EVALUATE(buyingParty, TokenValue.AsValue().AsText());

                                if TokenOrder.SelectToken('orderDetails', orderDetails) then
                                    if orderDetails.SelectToken('sellingParty', temptoken) then
                                        if temptoken.SelectToken('partyId', TokenValue) then
                                            EVALUATE(sellingParty, TokenValue.AsValue().AsText());
                                Custbill := '';
                                Custsell := '';
                                CustSell := AmazonID2CustNoShipto(sellingParty, buyingParty);
                                Custbill := AmazonID2CustNo(sellingParty, buyingParty, CustSell);
                                shipno := buyingParty;

                                if (Custbill <> '') and (AmazonORder <> '') then begin
                                    if createorClearAmazonorder(Custbill, CustSell, AmazonORder, Salesheader, sellingParty) then begin
                                        lineno := 1000;
                                        Salesheader.AmazonpurchaseOrderState := purchaseOrderState;
                                        if orderDetails.SelectToken('purchaseOrderDate', TokenValue) then begin
                                            orderdate := XMLdate2Date(format(TokenValue.AsValue().asText()));
                                            Salesheader.validate("Document Date", orderdate);
                                            Salesheader.validate("Order Date", orderdate);

                                            Salesheader.modify(true);

                                        end;

                                        if shiptoadd.get(shipno) then
                                            salesheader.SetShipToCustomerAddressFieldsFromShipToAddr(shiptoadd);
                                        Salesheader.Validate("Ship-to Code", shipno);
                                        Salesheader.modify(true);
                                        // 
                                        saleslineinit(Salesline, Salesheader, lineno);
                                        Salesline.Type := Salesline.Type::" ";
                                        Salesline."Description" := CopyStr(AmazonORder, 1, 100);
                                        Salesline.Modify(true);

                                        // deliveryWindow
                                        if orderDetails.SelectToken('deliveryWindow', TokenValue) then begin
                                            deliveryWindow := TokenValue.AsValue().asText();
                                            saleslineinit(Salesline, Salesheader, lineno);
                                            Salesline.Type := Salesline.Type::" ";
                                            Salesline."Description" := CopyStr('deliveryWindow:', 1, 100);
                                            Salesline.Modify(true);
                                            saleslineinit(Salesline, Salesheader, lineno);
                                            Salesline.Type := Salesline.Type::" ";
                                            Salesline."Description" := CopyStr(deliveryWindow, 1, 100);
                                            Salesline.Modify(true);
                                            // 2027-07-27
                                            // 123456789
                                            Clear(DD);
                                            Clear(MM);
                                            Clear(YYYY);
                                            clear(Shipdate);
                                            if Evaluate(YYYY, CopyStr(deliveryWindow, 1, 4)) then
                                                if Evaluate(MM, CopyStr(deliveryWindow, 6, 2)) then
                                                    if Evaluate(DD, CopyStr(deliveryWindow, 9, 2)) then
                                                        if (DD <> 0) and (mm <> 0) and (yyyy <> 0) then
                                                            shipdate := DMY2Date(DD, MM, YYYY);

                                            if Shipdate <> 0D then begin
                                                Salesheader.Amazonfirstwindowdate := Shipdate;
                                                Salesheader.Validate("Shipment Date", Shipdate);
                                                salesheader.Validate("Requested Delivery Date", Shipdate);
                                                Salesheader."Order Date" := Today;
                                                //Salesheader."Order Receipt Date" := Today;
                                                Salesheader."VAT Reporting Date" := Shipdate;
                                                Salesheader."Posting Date" := Shipdate;
                                                Salesheader."Document Date" := Shipdate;
                                                salesheader."Requested Delivery Date" := Shipdate;
                                                salesheader."Shipment Date" := Shipdate;

                                                Salesheader.Modify(true);
                                            end;
                                        end;


                                        // items (arrays)
                                        if orderDetails.SelectToken('items', TokenValue) then begin
                                            tokenarray := TokenValue.AsArray();
                                            foreach TokenValue in tokenarray do begin
                                                TokenValue.SelectToken('amazonProductIdentifier', TokenValue2);
                                                itemno := AmazASIN2ItemNo(TokenValue2.AsValue().asText());
                                                if itemno = '' then begin
                                                    TokenValue.SelectToken('vendorProductIdentifier', TokenValue2);
                                                    itemno := GLN2ItemNo(TokenValue2.AsValue().asText());
                                                end;
                                                if itemno <> '' then begin
                                                    saleslineinit(Salesline, Salesheader, lineno);
                                                    item.get(itemno);
                                                    if item."Block on Sales Order" then begin
                                                        itemsalesblocked := true;
                                                        item."Block on Sales Order" := false;
                                                        item.modify(false);
                                                    end;

                                                    if item.blocked then begin
                                                        itemblocked := true;
                                                        item.blocked := false;
                                                        item.modify(false);
                                                    end;
                                                    Salesline.Type := Salesline.Type::"item";
                                                    Salesline.Validate("No.", itemno);
                                                    Salesline.Modify(true);
                                                    if TokenValue.SelectToken('amazonProductIdentifier', TokenValue2) then begin
                                                        Salesline."Item Reference No." := TokenValue2.AsValue().AsText();
                                                        Salesline."Item Reference Type" := Salesline."Item Reference Type"::Customer;
                                                        Salesline."Item Reference Type No." := Salesheader."Sell-to Customer No.";
                                                        Salesline.Modify(true);

                                                    end;
                                                    //TokenValue.SelectToken('vendorProductIdentifier', TokenValue2);
                                                    //netCost  > amount 
                                                    if TokenValue.SelectToken('netCost', TokenValue2) then
                                                        if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                            EVALUATE(Salesline."Unit Price", format(TokenValue3.AsValue().AsDecimal()));
                                                            EVALUATE(Salesline.AmazconUnitprice, format(TokenValue3.AsValue().AsDecimal()));
                                                            Salesline.validate("Unit Price");
                                                            Salesline.Modify(true);
                                                        end;
                                                    //orderedQuantity > amount
                                                    if TokenValue.SelectToken('orderedQuantity', TokenValue2) then
                                                        if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                            EVALUATE(Salesline.Quantity, TokenValue3.AsValue().AsText());
                                                            Salesline.validate(Quantity);
                                                            Salesline.Modify(true);
                                                        end;
                                                    if Shipdate <> 0D then begin
                                                        Salesline.Validate("Shipment Date", Shipdate);
                                                        Salesline.Validate("Requested Delivery Date", Shipdate);
                                                        Salesline.Modify(true);
                                                    end;

                                                    if itemblocked then begin
                                                        Salesline."Description 2" := 'Item blocked';
                                                        if (item."End of Life Date" <> 0D) and (item."End of Life Date" < Salesheader."Document Date") then
                                                            Salesline."Description 2" := Salesline."Description 2" + ', EOL';
                                                        Salesline.Modify(true);
                                                        item.get(itemno);
                                                        item.blocked := true;
                                                        item.modify(false);
                                                    end;
                                                    if itemsalesblocked then begin
                                                        Salesline."Description 2" := 'Item sales blocked';
                                                        if (item."End of Life Date" <> 0D) and (item."End of Life Date" < Salesheader."Document Date") then
                                                            Salesline."Description 2" := Salesline."Description 2" + ', EOL';
                                                        Salesline.Modify(true);
                                                        item.get(itemno);
                                                        item."Block on Sales Order" := true;
                                                        item.modify(false);
                                                    end;

                                                end;
                                            end;
                                        end
                                    end;
                                end;
                            end;
                        end;
                    end else begin
                        IF jsonTokenMain.ReadFrom(jsonPayload) then begin
                            if jsonTokenMain.SelectToken('payload.orders', jsonTokenorders) then begin
                                jsonarrayMain := jsonTokenorders.AsArray();

                                foreach TokenOrder in jsonarrayMain do begin
                                    Clear(buyingParty);
                                    Clear(AmazonOrder);
                                    if TokenOrder.SelectToken('purchaseOrderNumber', TokenValue) then
                                        EVALUATE(AmazonORder, TokenValue.AsValue().AsText());
                                    if TokenOrder.SelectToken('purchaseOrderState', TokenValue) then
                                        EVALUATE(purchaseOrderState, TokenValue.AsValue().AsText());
                                    TokenOrderObject := TokenOrder.AsObject();
                                    if TokenOrder.SelectToken('orderDetails', orderDetails) then
                                        if orderDetails.SelectToken('buyingParty', temptoken) then
                                            if temptoken.SelectToken('partyId', TokenValue) then
                                                EVALUATE(buyingParty, TokenValue.AsValue().AsText());

                                    if TokenOrder.SelectToken('orderDetails', orderDetails) then
                                        if orderDetails.SelectToken('sellingParty', temptoken) then
                                            if temptoken.SelectToken('partyId', TokenValue) then
                                                EVALUATE(sellingParty, TokenValue.AsValue().AsText());
                                    Custbill := '';
                                    Custsell := '';
                                    CustSell := AmazonID2CustNoShipto(sellingParty, buyingParty);
                                    Custbill := AmazonID2CustNo(sellingParty, buyingParty, CustSell);
                                    shipno := buyingParty;

                                    if (Custbill <> '') and (AmazonORder <> '') then begin
                                        if createorClearAmazonorder(Custbill, CustSell, AmazonORder, Salesheader, sellingParty) then begin
                                            lineno := 1000;
                                            Salesheader.AmazonpurchaseOrderState := purchaseOrderState;
                                            if orderDetails.SelectToken('purchaseOrderDate', TokenValue) then begin
                                                orderdate := XMLdate2Date(format(TokenValue.AsValue().asText()));
                                                Salesheader.validate("Document Date", orderdate);
                                                Salesheader.validate("Order Date", orderdate);
                                                Salesheader.modify(true);
                                            end;
                                            if shiptoadd.get(shipno) then
                                                salesheader.SetShipToCustomerAddressFieldsFromShipToAddr(shiptoadd);
                                            Salesheader.Validate("Ship-to Code", shipno);
                                            Salesheader.modify(true);
                                            // 
                                            saleslineinit(Salesline, Salesheader, lineno);
                                            Salesline.Type := Salesline.Type::" ";
                                            Salesline."Description" := CopyStr(AmazonORder, 1, 100);
                                            Salesline.Modify(true);

                                            // deliveryWindow
                                            if orderDetails.SelectToken('deliveryWindow', TokenValue) then begin
                                                deliveryWindow := TokenValue.AsValue().asText();
                                                saleslineinit(Salesline, Salesheader, lineno);
                                                Salesline.Type := Salesline.Type::" ";
                                                Salesline."Description" := CopyStr('deliveryWindow:', 1, 100);
                                                Salesline.Modify(true);
                                                saleslineinit(Salesline, Salesheader, lineno);
                                                Salesline.Type := Salesline.Type::" ";
                                                Salesline."Description" := CopyStr(deliveryWindow, 1, 100);
                                                Salesline.Modify(true);
                                                // 2027-07-27
                                                // 123456789
                                                Clear(DD);
                                                Clear(MM);
                                                Clear(YYYY);
                                                clear(Shipdate);
                                                if Evaluate(YYYY, CopyStr(deliveryWindow, 1, 4)) then
                                                    if Evaluate(MM, CopyStr(deliveryWindow, 6, 2)) then
                                                        if Evaluate(DD, CopyStr(deliveryWindow, 9, 2)) then
                                                            if (DD <> 0) and (mm <> 0) and (yyyy <> 0) then
                                                                shipdate := DMY2Date(DD, MM, YYYY);
                                                if Shipdate <> 0D then begin
                                                    Salesheader.Amazonfirstwindowdate := Shipdate;
                                                    Salesheader.Validate("Shipment Date", Shipdate);
                                                    salesheader.Validate("Requested Delivery Date", Shipdate);
                                                    Salesheader."Order Date" := today;
                                                    // Salesheader."Order Receipt Date" := Today;
                                                    Salesheader."VAT Reporting Date" := Shipdate;
                                                    Salesheader."Posting Date" := Shipdate;
                                                    Salesheader."Document Date" := Shipdate;
                                                    salesheader."Requested Delivery Date" := Shipdate;
                                                    salesheader."Shipment Date" := Shipdate;
                                                    Salesheader.Modify(true);
                                                end;
                                            end;
                                            // items (arrays)
                                            if orderDetails.SelectToken('items', TokenValue) then begin
                                                tokenarray := TokenValue.AsArray();
                                                foreach TokenValue in tokenarray do begin
                                                    TokenValue.SelectToken('amazonProductIdentifier', TokenValue2);
                                                    itemno := AmazASIN2ItemNo(TokenValue2.AsValue().asText());
                                                    if itemno = '' then begin
                                                        TokenValue.SelectToken('vendorProductIdentifier', TokenValue2);
                                                        itemno := GLN2ItemNo(TokenValue2.AsValue().asText());
                                                    end;
                                                    itemblocked := false;
                                                    itemSalesblocked := false;

                                                    if itemno <> '' then begin
                                                        saleslineinit(Salesline, Salesheader, lineno);
                                                        item.get(itemno);
                                                        if item."Block on Sales Order" then begin
                                                            itemsalesblocked := true;
                                                            item."Block on Sales Order" := false;
                                                            item.modify(false);
                                                        end;

                                                        if item.blocked then begin
                                                            itemblocked := true;
                                                            item.blocked := false;
                                                            item.modify(false);
                                                        end;
                                                        Salesline.SetHideValidationDialog(false);
                                                        Salesline.Type := Salesline.Type::"item";
                                                        Salesline.Validate("No.", itemno);
                                                        Salesline.Modify(true);
                                                        if TokenValue.SelectToken('amazonProductIdentifier', TokenValue2) then begin
                                                            Salesline."Item Reference No." := TokenValue2.AsValue().AsText();
                                                            Salesline."Item Reference Type" := Salesline."Item Reference Type"::Customer;
                                                            Salesline."Item Reference Type No." := Salesheader."Sell-to Customer No.";
                                                            Salesline.Modify(true);
                                                        end;
                                                        amt := 0;
                                                        if TokenValue.SelectToken('netCost', TokenValue2) then
                                                            if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                                EVALUATE(Amt, format(TokenValue3.AsValue().AsDecimal()));

                                                            end;
                                                        //orderedQuantity > amount
                                                        if TokenValue.SelectToken('orderedQuantity', TokenValue2) then
                                                            if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                                EVALUATE(Salesline.Quantity, TokenValue3.AsValue().AsText());
                                                                Salesline.AmazorderedQuantity := Salesline.Quantity;
                                                                Salesline.validate(Quantity);
                                                                salesline.AmazconUnitprice := amt;
                                                                Salesline.validate("Unit Price", amt);
                                                                Salesline.Modify(true);
                                                            end;

                                                        if Shipdate <> 0D then begin
                                                            Salesline.Validate("Shipment Date", Shipdate);
                                                            Salesline.Validate("Requested Delivery Date", Shipdate);
                                                            Salesline.Modify(true);
                                                        end;

                                                        if itemblocked then begin
                                                            Salesline."Description 2" := 'Item blocked';
                                                            if (item."End of Life Date" <> 0D) and (item."End of Life Date" < Salesheader."Document Date") then
                                                                Salesline."Description 2" := Salesline."Description 2" + ', EOL';
                                                            Salesline.Modify(true);
                                                            item.get(itemno);
                                                            item.blocked := true;
                                                            item.modify(false);
                                                        end;
                                                        if itemsalesblocked then begin
                                                            Salesline."Description 2" := 'Item sales blocked';
                                                            if (item."End of Life Date" <> 0D) and (item."End of Life Date" < Salesheader."Document Date") then
                                                                Salesline."Description 2" := Salesline."Description 2" + ', EOL';
                                                            Salesline.Modify(true);
                                                            item.get(itemno);
                                                            item."Block on Sales Order" := true;
                                                            item.modify(false);
                                                        end;
                                                    end else begin
                                                        // amazonitem missing
                                                        saleslineinit(Salesline, Salesheader, lineno);
                                                        salesline.Description := TokenValue2.AsValue().asText();
                                                        if TokenValue.SelectToken('netCost', TokenValue2) then
                                                            if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                                EVALUATE(Amt, format(TokenValue3.AsValue().AsDecimal()));



                                                            end;
                                                        //orderedQuantity > amount
                                                        if TokenValue.SelectToken('orderedQuantity', TokenValue2) then
                                                            if TokenValue2.SelectToken('amount', TokenValue3) then begin
                                                                // EVALUATE(Salesline.Quantity, TokenValue3.AsValue().AsText());
                                                                Salesline."Description 2" := 'Price:' + format(amt);
                                                                salesline.AmazconUnitprice := amt;
                                                                Salesline.Modify(true);
                                                                Salesline."Description 2" := Salesline."Description 2" + ',qty:' + TokenValue3.AsValue().AsText();
                                                                Salesline.Modify(true);
                                                            end;
                                                    end;
                                                end
                                            end;
                                        end;

                                    end;
                                end;
                            end;
                        end;
                    end;
                end;
            until Amazonsetup.next = 0;
    end;

    procedure RemoveOpenClosedRejectedAmazon()
    var
        salesheader: Record "Sales Header";
    begin
        salesheader.setrange("Document Type", salesheader."Document Type"::Order);
        salesheader.setrange(status, salesheader.Status::Open);
        salesheader.setfilter(AmazonePoNo, '<>%1', '');
        if salesheader.FindSet() then
            repeat
                if (salesheader.AmazconfirmationStatus = 'REJECTED') and (salesheader.AmazonpurchaseOrderState = 'CLOSED') then
                    salesheader.Delete(true);
            until salesheader.next = 0;


    end;



    procedure UpdateMainAmazonstatus()
    var
        Salesheader: record "Sales Header";
    begin
        Salesheader.setrange("Document Type", Salesheader."Document Type"::Order);
        //  Salesheader.setrange(Status, Salesheader.Status::Open);
        Salesheader.setfilter(AmazonSellpartyid, '<>%1', '');
        salesheader.setfilter(AmazonePoNo, '<>%1', '');
        if Salesheader.findset Then
            repeat
                UpdateAmazonstatus(Salesheader);
            until Salesheader.Next = 0


    end;

    procedure UpdateAmazonstatus(Salesheader: record "Sales Header")
    var
        ResponseString: text;
        jsonTokenMain: JsonToken;
        jsonTokenorders: JsonToken;
        jsonarrayMain: JsonArray;
        TokenOrder: JsonToken;
        purchaseOrderStatus: text[30];
        amazonsetup: record "Amazon Setup";
        Shipto: record "Ship-to Address";
        AmazonORder: text[35];
        TokenValue: JsonToken;
        TokenValue2: JsonToken;
        TokenValue3: JsonToken;
        TokenValue4: JsonToken;
        temptoken: JsonToken;
        tokenarray: JsonArray;
        orderDetails: Jsontoken;
        confirmationStatus: text[30];
        customer: Record customer;
        itemno: code[20];
        Salesline: Record "Sales Line";
        buyingParty: code[20];
        sellingParty: code[20];
        Custbill: code[20];
        CustSell: code[20];
        ShipCode: code[20];
    begin
        if Salesheader.AmazonePoNo <> '' then
            if GETAmazonOrderStatus(ResponseString, Salesheader.AmazonSellpartyid, Salesheader) then begin

                IF jsonTokenMain.ReadFrom(ResponseString) then begin
                    if jsonTokenMain.SelectToken('payload.ordersStatus', jsonTokenorders) then begin
                        jsonarrayMain := jsonTokenorders.AsArray();

                        foreach TokenOrder in jsonarrayMain do begin
                            //    Clear(buyingParty);
                            Clear(AmazonOrder);
                            if TokenOrder.SelectToken('purchaseOrderNumber', TokenValue) then
                                EVALUATE(AmazonORder, TokenValue.AsValue().AsText());
                            if TokenOrder.SelectToken('purchaseOrderStatus', TokenValue) then
                                EVALUATE(purchaseOrderStatus, TokenValue.AsValue().AsText());

                            // >>
                            if TokenOrder.SelectToken('sellingParty', temptoken) then
                                if temptoken.SelectToken('partyId', TokenValue) then
                                    EVALUATE(buyingParty, TokenValue.AsValue().AsText());

                            if TokenOrder.SelectToken('shipToParty', temptoken) then
                                if temptoken.SelectToken('partyId', TokenValue) then
                                    EVALUATE(sellingParty, TokenValue.AsValue().AsText());

                            CustSell := AmazonID2CustNoShipto(buyingParty, sellingParty);
                            Custbill := AmazonID2CustNo(buyingParty, sellingParty, CustSell);
                            ShipCode := sellingParty;

                            IF amazonsetup.get(Salesheader.AmazonSellpartyid) then
                                if amazonsetup.UpdateCustOnStatus then begin
                                    Salesheader."Bill-to Customer No." := Custbill;
                                    customer.get(Custbill);
                                    Salesheader."Bill-to VAT Registration Code" := customer."VAT Registration No.";
                                    Salesheader."Bill-to Address" := customer.Address;
                                    Salesheader."Bill-to Address 2" := customer."Address 2";
                                    Salesheader."Bill-to City" := customer.City;
                                    Salesheader."Bill-to Country/Region Code" := customer."Country/Region Code";
                                    Salesheader."Bill-to Name" := customer.Name;
                                    Salesheader."Bill-to Name 2" := customer."Name 2";
                                    Salesheader."Bill-to Post Code" := customer."Post Code";
                                    Salesheader."Sell-to Customer No." := CustSell;
                                    customer.get(CustSell);
                                    Salesheader."VAT Registration No." := customer."VAT Registration No.";
                                    Salesheader."Sell-to Address" := customer.Address;
                                    Salesheader."Sell-to Address 2" := customer."Address 2";
                                    Salesheader."Sell-to City" := customer.City;
                                    Salesheader."Sell-to Country/Region Code" := customer."Country/Region Code";
                                    Salesheader."Sell-to Customer Name" := customer.Name;
                                    Salesheader."Sell-to Customer Name 2" := customer."Name 2";
                                    Salesheader."Sell-to Post Code" := customer."Post Code";
                                    Shipto.Get(CustSell, ShipCode);
                                    Salesheader."Ship-to VAT" := customer."VAT Registration No.";
                                    Salesheader."Ship-to Address" := Shipto.Address;
                                    Salesheader."Ship-to Address 2" := Shipto."Address 2";
                                    Salesheader."Ship-to City" := Shipto.City;
                                    Salesheader."Ship-to Country/Region Code" := Shipto."Country/Region Code";
                                    Salesheader."Ship-to Post Code" := Shipto."Post Code";
                                    Salesheader.modify(false)
                                end;
                            //<<




                            if Salesheader.AmazonePoNo = AmazonORder then begin
                                Salesheader.AmazonpurchaseOrderState := purchaseOrderStatus;
                                Salesheader.modify(false);
                                if TokenOrder.SelectToken('itemStatus', TokenValue) then begin
                                    tokenarray := TokenValue.AsArray();
                                    foreach TokenValue in tokenarray do begin


                                        TokenValue.SelectToken('buyerProductIdentifier', TokenValue2);
                                        itemno := AmazASIN2ItemNo(TokenValue2.AsValue().asText());
                                        if itemno = '' then begin
                                            TokenValue.SelectToken('vendorProductIdentifier', TokenValue2);
                                            itemno := GLN2ItemNo(TokenValue2.AsValue().asText());
                                        end;


                                        if itemno <> '' then begin
                                            Salesline.setrange("Document No.", Salesheader."No.");
                                            Salesline.setrange("Document Type", Salesheader."Document type");
                                            Salesline.setrange(type, Salesline.Type::Item);
                                            Salesline.Setrange("No.", itemno);
                                            if Salesline.findset() then begin
                                                if TokenValue.SelectToken('acknowledgementStatus', TokenValue2) then begin
                                                    if TokenValue2.SelectToken('confirmationStatus', TokenValue3) then begin
                                                        confirmationStatus := TokenValue3.AsValue().asText();
                                                        Salesline.AmazconfirmationStatus := confirmationStatus;
                                                        Salesline.Modify(false);
                                                        Salesheader.AmazconfirmationStatus := confirmationStatus;
                                                        Salesheader.modify(false);
                                                    end;
                                                    if TokenValue2.SelectToken('acceptedQuantity', TokenValue3) then begin
                                                        if TokenValue3.SelectToken('amount', TokenValue4) then begin
                                                            Salesline.AmazacceptedQuantity := TokenValue4.AsValue().AsDecimal();
                                                            Salesline.Modify(false);

                                                        end
                                                    end;
                                                    if TokenValue2.SelectToken('rejectedQuantity', TokenValue3) then begin
                                                        if TokenValue3.SelectToken('amount', TokenValue4) then begin
                                                            Salesline.AmazrejectedQuantity := TokenValue4.AsValue().AsDecimal();
                                                            Salesline.Modify(false);

                                                        end
                                                    end

                                                END;
                                                if TokenValue.SelectToken('orderedQuantity', TokenValue2) then begin
                                                    if TokenValue2.SelectToken('orderedQuantity', TokenValue3) then begin
                                                        if TokenValue3.SelectToken('amount', TokenValue4) then begin
                                                            Salesline.AmazorderedQuantity := TokenValue4.AsValue().AsDecimal();
                                                            Salesline.Modify(false);

                                                        end
                                                    end;
                                                end

                                            end;
                                        end
                                    end;
                                end;
                            end;
                            Salesline.setrange("Document No.", Salesheader."No.");
                            Salesline.setrange("Document Type", Salesheader."Document type");
                            Salesline.setrange(type, Salesline.Type::Item);
                            Salesline.Setrange("No.");
                            if Salesline.findset() then
                                repeat
                                    if Salesline.AmazconfirmationStatus in ['ACCEPTED', 'PARTIALLY_ACCEPTED'] then begin
                                        Salesheader.AmazconfirmationStatus := Salesline.AmazconfirmationStatus;
                                        Salesheader.modify(false);
                                    end;
                                until Salesline.next = 0;

                        end;

                    end;
                end;
            end;
    end;



    procedure saleslineinit(var Salesline: Record "Sales Line"; salesheader: record "Sales Header"; var lastline: Integer)
    begin
        lastline := lastline + 10000;
        Salesline.Init;
        Salesline.Validate("Document Type", salesheader."Document Type");
        Salesline.validate("Document No.", salesheader."No.");
        Salesline."Line No." := lastline;
        Salesline.INSERT(TRUE);
    end;

    procedure GLN2ItemNo(GLN: text): code[20]
    var
        item: record item;
    begin
        item.setrange(GTIN, copystr(GLN, 1, 14));
        if item.findset then
            exit(item."No.");
        exit('');
    end;


    procedure AmazASIN2ItemNo(AmazASIN: code[20]): code[20]
    var
        item: record item;
    begin
        item.setrange(Amaz_ASIN, AmazASIN);
        if item.findset then
            exit(item."No.");
        exit('');
    end;

    procedure XMLdate2Date(datetext: text): date
    var
        year: integer;
        mm: integer;
        dd: integer;
        datetotest: date;
    begin
        EVALUATE(Year, COPYSTR(datetext, 1, 4));
        EVALUATE(mm, COPYSTR(datetext, 6, 2));
        EVALUATE(dd, COPYSTR(datetext, 9, 2));
        if EVALUATE(datetotest, FORMAT(DMY2DATE(dd, mm, Year))) then
            exit(datetotest);
        exit(today);
    end;

    procedure createorClearAmazonorder(billcustomerno: code[20]; sellcustomerno: code[20]; Amazonorder: code[35]; var SalesRecord: record "Sales Header"; Partyid: code[10]): Boolean
    var
        salesline: record "Sales Line";
        NoSeriesMgt: Codeunit "No. Series"; //UpgradeReady
        salesSetup: Record "Sales & Receivables Setup";
        Amazonsetup: record "Amazon Setup";
    begin
        SalesRecord.setrange("Document Type", SalesRecord."Document Type"::Order);
        SalesRecord.setrange(AmazonePoNo, Amazonorder);
        SalesRecord.setrange(AmazonSellpartyid, Partyid);
        if SalesRecord.findset then begin
            if SalesRecord.status = SalesRecord.status::Released Then begin
                exit(false); // NOT UPDATES
            end else begin
                salesline.setrange("Document Type", SalesRecord."Document Type");
                salesline.setrange("Document No.", SalesRecord."No.");
                salesline.DeleteAll(true);

                exit(true);
            end;

        end else begin
            salesSetup.get();
            SalesRecord.init;
            SalesRecord."Document Type" := SalesRecord."Document Type"::Order;
            SalesRecord."No." := NoSeriesMgt.GetNextNo(salesSetup."Order Nos.", today, true);
            SalesRecord.validate(AmazonePoNo, Amazonorder);
            SalesRecord.validate("External Document No.", Amazonorder);
            SalesRecord.insert(false);
            // Flyt til setup >>
            Amazonsetup.get(Partyid);
            salesrecord."Sales Order Type" := salesrecord."Sales Order Type"::Normal;
            SalesRecord."Location Code" := Amazonsetup.Locationcode;
            if SalesRecord."Location Code" = '' then
                SalesRecord."Location Code" := 'VCK ZNET';
            // Flyt til setup <<
            SalesRecord.validate("Sell-to Customer No.", sellcustomerno);
            SalesRecord.validate("Bill-to Customer No.", billcustomerno);
            SalesRecord.Validate(AmazonSellpartyid, Partyid);
            SalesRecord.Validate("Your Reference", Amazonorder);
            SalesRecord."Posting Date" := Today;
            SalesRecord.validate("Requested delivery Date", Today);
            SalesRecord.Modify(true);
            exit(true);
        end;

    end;


    procedure vatBilltocustomer(CustNo: code[20]): Code[20]
    var

        Cust: record customer;
    begin
        Cust.get(custno);
        exit(cust."VAT Registration No.")

    end;

    procedure CustNo2AmazonID(CustNo: code[20]): Code[10]
    var

        Cust: record customer;
    begin
        Cust.get(custno);
        if cust.AMAZONID <> '' Then
            exit(cust.AMAZONID)
        else
            error('Amazon ID missing for customer', CustNo);
    end;

    procedure AmazonID2CustNo(Amazonid: Code[10]; partyid: Code[10]; sellcust: code[20]): code[20]
    var
        customer: record customer;
        customer2: record customer;
        Amazonsetup: Record "Amazon Setup";

    begin
        if sellcust <> '' then begin
            customer2.get(sellcust);
            if customer."Bill-to Customer No." <> '' then
                exit(customer."Bill-to Customer No.");
        end;

        customer.setrange(AMAZONID, Amazonid);
        if customer.findset then begin
            exit(customer."No.")
        end else begin
            error('%1 is missing', Amazonid);
        end;

    end;

    procedure AmazonID2CustNoShipto(Amazonid: Code[10]; partyid: Code[10]): code[20]
    var
        customer: record customer;
        customerCreate: record customer;
        ShiptoAddress: Record "Ship-to Address";
        Amazonsetup: Record "Amazon Setup";

    begin
        customer.SETFILTER(AMAZONID, '<>%1', '');
        if customer.findset then
            repeat
                ShiptoAddress.setrange("Customer No.", customer."No.");
                ShiptoAddress.setrange(Code, partyid);
                ShiptoAddress.setfilter(Address, '<>%1', '');
                IF ShiptoAddress.findset then
                    exit(customer."No.");
            until customer.next = 0;
        Amazonsetup.get(Amazonid);
        customer.SETRANGE(AMAZONID, Amazonid);
        if customer.findset then begin
            if Amazonsetup.testmode then begin
                if not ShiptoAddress.get(customer."No.", partyid) then begin
                    ShiptoAddress.init;
                    ShiptoAddress."Customer No." := customer."No.";
                    ShiptoAddress.code := partyid;
                    ShiptoAddress.insert;
                end;
                exit(customer."No.");
            end;
        end;
        error('%1 is missing, ship %2', Amazonsetup.ZyxelPartyid, Amazonid);

    end;





    procedure GETAmazonOrder(var ResponseString: text; NordiskPartyid: code[10]; amazdocno: code[20]): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;

    begin
        Amazsetup.get(NordiskPartyid);

        IF GetnewToken(newtoken, NordiskPartyid) then begin
            httpcontent.GetHeaders(contentHeaders);
            contentHeaders.Clear();
            request.GetHeaders(contentHeaders);
            contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Add('Accept', 'application/json');
            if amazdocno = '' then
                request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET, Amazsetup.URL_PO_GET_status));
            if amazdocno <> '' then
                request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET_order, amazdocno));
            request.Method := 'GET';

            if not (client.send(request, responseMessage)) then begin
                message('Url not working : ' + request.GetRequestUri);
                exit(false);
            end;

            if not (responseMessage.IsSuccessStatusCode()) then begin
                Message('Status code: %1\Description: %2, (%3)', responseMessage.HttpStatusCode(), responseMessage.ReasonPhrase(), NordiskPartyid);
                exit(false);
            end;

            responseMessage.Content().ReadAs(content);

            // Save the data of the InStream as a file.
            if (userid in ['PGR 1', 'ZYEU\PELLE.GRONBERG']) and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon__%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            ResponseString := content;
            exit(true);

        end;


    end;



    procedure GETAmazonOrderStatus(var ResponseString: text; NordiskPartyid: code[10]; salesheader: record "Sales Header"): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;

    begin
        Amazsetup.get(NordiskPartyid);

        IF GetnewToken(newtoken, NordiskPartyid) then begin
            httpcontent.GetHeaders(contentHeaders);
            contentHeaders.Clear();
            request.GetHeaders(contentHeaders);
            contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Add('Accept', 'application/json');

            request.SetRequestUri(StrSubstNo(Amazsetup.URL_GET_status_Purchase, salesheader.AmazonePoNo));
            request.Method := 'GET';

            if not (client.send(request, responseMessage)) then begin
                message('Url not working : ' + request.GetRequestUri);
                exit(false);
            end;

            if not (responseMessage.IsSuccessStatusCode()) then begin
                Message('Status code: %1\Description: %2, (%3)', responseMessage.HttpStatusCode(), responseMessage.ReasonPhrase());
                exit(false);
            end;

            responseMessage.Content().ReadAs(content);

            // Save the data of the InStream as a file.
            if (UPPERCASE(userid).Contains('PELLE')) and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon__%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            ResponseString := content;
            exit(true);

        end;


    end;

    procedure SentAllAmazonInvoice(sInvNo: code[20])
    var
        sInvhead: record "Sales Invoice Header";
        sInvhead2: record "Sales Invoice Header";
    begin
        if sInvNo <> '' then
            sInvhead.Setrange("No.", sInvNo);
        sInvhead.Setfilter(AmazonInvSent, '<>%1', 0DT);
        sInvhead.setfilter(AmazonePoNo, '<>%1', '');
        if sInvhead.findset then
            repeat
                if SentAmazonInvoice(sInvhead) then begin
                    sInvhead2.get(sInvhead."No.");
                    sInvhead2.AmazonInvSent := CurrentDateTime;
                    sInvhead2.Modify(false);
                end;
                Commit;
            until sInvhead.Next = 0;
    end;



    procedure SentAmazonInvoice(Sinv: record "Sales Invoice Header"): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;
    begin
        Amazsetup.get(Sinv.AmazonSellpartyid);
        if not (Amazsetup.testmode) and GuiAllowed then
            if Sinv.AmazonInvSent <> 0DT then
                exit;

        temptext := makeJsonPayloadInvoice(Sinv, Sinv.AmazonSellpartyid);
        if temptext <> '' then
            IF GetnewToken(newtoken, Sinv.AmazonSellpartyid) then begin
                httpcontent.writefrom(temptext);
                httpcontent.GetHeaders(contentHeaders);
                // contentHeaders.Add('Accept', 'application/json');
                // contentHeaders.Clear();
                // request.GetHeaders(contentHeaders);
                //  request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET, Amazsetup.URL_PO_GET_status));
                // request.Method := 'GET';
                HttpContent.GetHeaders(contentHeaders);
                contentHeaders.Add('x-amz-access-token', newtoken);
                contentHeaders.Remove('Content-Type');
                contentHeaders.Add('Content-Type', 'application/json');
                // contentHeaders.Add('Content-Length', format(StrLen(temptext)));

                if not (client.post(Amazsetup.URL_Post_Invoice, HttpContent, httpResponse)) then begin
                    Message('Url not workign : %1 %2 %3', Amazsetup.URL_Post_Invoice, httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
                    exit(false);
                end;
                if not (httpResponse.IsSuccessStatusCode()) then begin
                    httpResponse.Content().ReadAs(content);
                    Message('Status code: %1\Description: %2, (%3)', httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), copystr(content, 1, 512));
                    exit(false);
                end;

                // TEMP TEST >>
                httpResponse.Content().ReadAs(content);

                // Save the data of the InStream as a file.
                if (Amazsetup.testmode) and GuiAllowed then begin
                    message('ok: %1', copystr(content, 1, 512));
                    TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                    outStr.WriteText(content + ' ' + temptext);
                    TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                    fileName := StrSubstNo('Amazon_inv_%1_.txt', format(responseMessage.HttpStatusCode()));
                    File.DownloadFromStream(inStr, 'Export', '', '', fileName);
                end;
                // TEMP TEST >>
                exit(true);
            end;
    end;



    procedure SetAmazonOrderRejected(SO: record "Sales Header"; NordiskPartyid: code[10]): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        httpcontents: HttpContent;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;

    begin
        if SO.Status = SO.Status::Released then
            exit;
        Amazsetup.get(so.AmazonSellpartyid);
        temptext := makeJsonPayloadAcknowledgement(SO, so.AmazonSellpartyid);
        if not Amazsetup.NoSendfilonPost then
            IF GetnewToken(newtoken, so.AmazonSellpartyid) then begin
                httpcontent.writefrom(temptext);
                httpcontent.GetHeaders(contentHeaders);
                contentHeaders.Add('x-amz-access-token', newtoken);
                contentHeaders.Remove('Content-Type');
                contentHeaders.Add('Content-Type', 'application/json');
                if not (client.post(Amazsetup.URL_Set_AKN, HttpContent, httpResponse)) then
                    Message('Url not working: ' + Amazsetup.URL_Set_AKN);

                if not (httpResponse.IsSuccessStatusCode()) then begin
                    httpcontents := httpResponse.Content();
                    httpcontents.ReadAs(content);

                    Message('Status code: %1\Description: %2, (%3) \%4 \%5\%6', responseMessage.HttpStatusCode(), responseMessage.ReasonPhrase(), content, newtoken);
                    exit(false);
                end;

                responseMessage.Content().ReadAs(content);

                // Save the data of the InStream as a file.
                if Amazsetup.testmode and GuiAllowed then begin
                    TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                    httpcontents := httpResponse.Content();
                    httpcontents.ReadAs(content);
                    outStr.WriteText(content + ' ' + newtoken + ' ' + temptext);
                    TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                    fileName := StrSubstNo('Amazon__%1_.txt', format(responseMessage.HttpStatusCode()));
                    File.DownloadFromStream(inStr, 'Export', '', '', fileName);
                end;
                exit(true);

            end;


    end;



    procedure GetnewToken(var token: text; NordiskPartyid: code[10]): Boolean
    var
        client: HttpClient;
        responseMessage: HttpResponseMessage;
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        HttpHeadersContent: HttpHeaders;
        request: HttpRequestMessage;
        content: Text;
        url: Text;
        Amazsetup: record "Amazon Setup";
        Messagetxt: Text;
        Statustext: Text;
        temptext: text;
        Jsontoken: JsonToken;
        jsonobject: JsonObject;
        tmpString: text;
        resfreshtoken: text;
        TypeHelper: Codeunit "Type Helper";
    begin
        Amazsetup.get(NordiskPartyid);
        client.SetBaseAddress(Amazsetup."Token endpoint");
        //Messagetxt := makeJSONRefreshtoken();
        tmpString := 'client_id=' + TypeHelper.UrlEncode(Amazsetup.client_id) +
                    '&client_secret=' + TypeHelper.UrlEncode(Amazsetup.Client_Secret) +
                    '&refresh_token=' + TypeHelper.UrlEncode(Amazsetup.Refresh_token) +
                    '&grant_type=' + TypeHelper.UrlEncode(Amazsetup.grant_type);

        // https://forum.mibuso.com/discussion/76035/using-a-x-www-form-urlencoded-rest-api-with-business-central-to-get-token

        Httpcontent.WriteFrom(tmpString);
        Httpcontent.ReadAs(tmpString);
        contentHeaders := client.DefaultRequestHeaders();
        //contentHeaders.Add('accept', '*/*');

        //contentHeaders.Add('Host', 'app.iex.dk');
        HttpContent.GetHeaders(HttpHeadersContent);
        HttpHeadersContent.Add('charset', 'UTF-8');
        HttpHeadersContent.Remove('Content-Type');
        HttpHeadersContent.Add('Content-Type', 'application/x-www-form-urlencoded');

        if not (client.post(Amazsetup."Token endpoint", HttpContent, responseMessage)) then begin
            Message('Url not working: ' + Amazsetup."Token endpoint");
            exit(false);
        end;

        if not (responseMessage.IsSuccessStatusCode()) then begin
            if Amazsetup.testmode then begin
                error('http error:\' +
                               'Status code: %1\' +
                             'Description: %2 (%4) %3',
                             responseMessage.HttpStatusCode(),
                             responseMessage.ReasonPhrase(), url, NordiskPartyid);
            end else
                Message('http error:\' +
                      'Status code: %1\' +
                    'Description: %2 (%4) %3',
                    responseMessage.HttpStatusCode(),
                    responseMessage.ReasonPhrase(), url, NordiskPartyid);
            exit(false);
        end else begin
            if responseMessage.HttpStatusCode() = 200 Then begin
                Httpcontent := responseMessage.Content();
                Httpcontent.ReadAs(temptext);
                Jsontoken.ReadFrom(temptext);
                jsonobject := Jsontoken.AsObject();
                jsonobject.Get('refresh_token', Jsontoken);
                resfreshtoken := Jsontoken.AsValue().AsText();
                Amazsetup.Refresh_token := resfreshtoken;
                Amazsetup.modify();


                jsonobject.Get('access_token', Jsontoken);
                token := Jsontoken.AsValue().AsText();
                EXIT(TRUE);
            end;
        end;

        EXIT(FALSE);

    end;


    procedure getrestrictedDataToken(NordiskPartyid: code[10]; rMethod: text; rpath: text; rdataElements: list of [text]; var rToken: text): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        httpcontents: HttpContent;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;

    begin
        Amazsetup.get(NordiskPartyid);
        temptext := makeJsonPayloadrestrictedDataToken(NordiskPartyid, rMethod, rpath, rdataElements);
        IF GetnewToken(newtoken, Amazsetup.code) then begin
            httpcontent.writefrom(temptext);
            httpcontent.GetHeaders(contentHeaders);
            contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Remove('Content-Type');
            contentHeaders.Add('Content-Type', 'application/json');
            if not (client.post(Amazsetup.URL_Get_RCT, HttpContent, httpResponse)) then
                Message('Url not working: ' + Amazsetup.URL_Set_AKN);

            if not (httpResponse.IsSuccessStatusCode()) then begin
                httpcontents := httpResponse.Content();
                httpcontents.ReadAs(content);

                Message('Status code: %1\Description: %2, (%3) \%4 \%5\%6', responseMessage.HttpStatusCode(), responseMessage.ReasonPhrase(), content, newtoken);
                exit(false);
            end;

            responseMessage.Content().ReadAs(content);

            // Save the data of the InStream as a file.
            if Amazsetup.testmode and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                httpcontents := httpResponse.Content();
                httpcontents.ReadAs(content);
                outStr.WriteText(content + ' ' + newtoken + ' ' + temptext);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon__%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            // ResponseString := content;
            exit(true);

        end;


    end;


    /// <summary>
    /// Gets a Restricted Data Token (RDT) from the Amazon SP-API Tokens API.
    /// The RDT must be used instead of the normal LWA access token when calling
    /// restricted SP-API operations that return PII (e.g. buyerInfo, shippingAddress).
    /// Ref: https://developer-docs.amazon.com/sp-api/docs/authorization-with-the-restricted-data-token
    /// POST /tokens/2021-03-01/restrictedDataToken
    /// </summary>
    procedure GetNewRestrictedDataToken(var token: Text; NordiskPartyid: Code[10]; rMethod: Text; rPath: Text; rdataElements: List of [Text]): Boolean
    var
        Amazsetup: Record "Amazon Setup";
        client: HttpClient;
        request: HttpRequestMessage;
        httpContent: HttpContent;
        contentHeaders: HttpHeaders;
        httpResponse: HttpResponseMessage;
        lwaToken: Text;
        jsonPayload: Text;
        responseText: Text;
        jsonToken: JsonToken;
        jsonObject: JsonObject;
        TokensEndpoint: Text;
    begin
        Amazsetup.Get(NordiskPartyid);

        // Step 1: Get a standard LWA access token to authenticate the Tokens API call
        if not GetnewToken(lwaToken, NordiskPartyid) then
            exit(false);

        // Step 2: Build the JSON body for createRestrictedDataToken
        // { "targetApplication": "...", "restrictedResources": [{ "method": "GET", "path": "...", "dataElements": ["buyerInfo"] }] }
        jsonPayload := makeJsonPayloadrestrictedDataToken(NordiskPartyid, rMethod, rPath, rdataElements);

        // Step 3: POST to the Tokens API endpoint
        // Endpoint: https://sellingpartnerapi-{region}.amazon.com/tokens/2021-03-01/restrictedDataToken
        TokensEndpoint := Amazsetup.URL_Get_RCT;

        httpContent.WriteFrom(jsonPayload);
        httpContent.GetHeaders(contentHeaders);
        contentHeaders.Remove('Content-Type');
        contentHeaders.Add('Content-Type', 'application/json');

        request.Method := 'POST';
        request.SetRequestUri(TokensEndpoint);
        request.GetHeaders(contentHeaders);
        contentHeaders.Add('x-amz-access-token', lwaToken);
        contentHeaders.Add('Accept', 'application/json');
        //request.GetHeaders().Add('x-amz-access-token', lwaToken);

        request.Content := httpContent;

        if not client.Send(request, httpResponse) then begin
            Message('Restricted Data Token request failed - could not connect to: %1', TokensEndpoint);
            exit(false);
        end;

        if not httpResponse.IsSuccessStatusCode() then begin
            httpResponse.Content().ReadAs(responseText);
            if Amazsetup.testmode then
                Error('Restricted Data Token error:\Status: %1\Reason: %2\Body: %3',
                      httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), responseText)
            else
                Message('Restricted Data Token error:\Status: %1\Reason: %2',
                        httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
            exit(false);
        end;

        // Step 4: Parse the response and extract the restrictedDataToken
        // Response: { "restrictedDataToken": "...", "expiresIn": 3600 }
        httpResponse.Content().ReadAs(responseText);
        if not jsonToken.ReadFrom(responseText) then begin
            Message('Could not parse Restricted Data Token response: %1', responseText);
            exit(false);
        end;

        jsonObject := jsonToken.AsObject();
        if not jsonObject.Get('restrictedDataToken', jsonToken) then begin
            Message('restrictedDataToken field not found in response: %1', responseText);
            exit(false);
        end;

        token := jsonToken.AsValue().AsText();
        exit(token <> '');
    end;


    Procedure makeJsonPayloadAcknowledgement(SO: record "Sales header"; NordiskPartyid: code[10]): text
    var
        Amazsetup: Record "Amazon Setup";
        Payload: JsonObject;
        OrderAcknowledgementArray: JsonArray;
        OrderAcknowledgement: JsonObject;
        item: JsonObject;
        salesline: record "Sales Line";
        itemarray: JsonArray;
        TempBlob: Codeunit "Temp Blob";
        sellingParty: JsonObject;
        order: JsonObject;
        partyId: JsonObject;
        itemAcknowledgements: JsonObject;
        itemAcknowledgementsarray: JsonArray;
        ItemQuantity: JsonObject;
        outStr: OutStream;
        inStr: InStream;
        TempFile: File;
        fileName: Text;
        totextvar: text;
        itemrec: record item;
        Counter: integer;
    begin

        Amazsetup.get(NordiskPartyid);

        OrderAcknowledgement.add('purchaseOrderNumber', so.AmazonePoNo);
        partyId.Add('partyId', Amazsetup.ZyxelPartyid);
        OrderAcknowledgement.add('sellingParty', partyId);
        OrderAcknowledgement.add('acknowledgementDate', format(CurrentDateTime, 0, 9));

        // MANGLER RESTEN
        salesline.setrange("Document No.", so."No.");
        salesline.setrange("Document Type", so."Document Type");
        salesline.SetRange(type, salesline.type::Item);
        if salesline.findset Then
            repeat
                itemrec.get(salesline."No.");
                Counter := Counter + 1;
                item.add('itemSequenceNumber', Counter);
                item.add('amazonProductIdentifier', Salesline."Item Reference No.");
                item.add('vendorProductIdentifier', itemrec.GTIN);
                ItemQuantity.add('amount', salesline.AmazorderedQuantity);
                ItemQuantity.add('unitOfMeasure', 'Eaches');
                item.add('orderedQuantity', ItemQuantity);
                Clear(ItemQuantity);
                if (salesline.Quantity) > 0 then begin
                    //  {
                    //               "acknowledgementCode": "Accepted",
                    //               "acknowledgedQuantity": {
                    //                 "amount": 6
                    //               },
                    //               "scheduledShipDate": "2019-07-17T19:17:34.304Z"
                    //             },
                    itemAcknowledgements.add('acknowledgementCode', 'Accepted');
                    ItemQuantity.add('amount', SalesLine.Quantity);
                    ItemQuantity.add('unitOfMeasure', 'Eaches');
                    itemAcknowledgements.add('acknowledgedQuantity', ItemQuantity);
                    itemAcknowledgements.add('scheduledShipDate', format(CreateDateTime(SalesLine."Shipment Date", 000000T), 0, 9));  //picking date
                    itemAcknowledgementsarray.add(itemAcknowledgements);
                    Clear(ItemQuantity);
                    clear(itemAcknowledgements);
                end else if (salesline.AmazorderedQuantity - salesline.Quantity) > 0 then begin  // else added 16/07-2025
                    //               {
                    //                 "acknowledgementCode": "Rejected",
                    //                 "acknowledgedQuantity": {
                    //                   "amount": 10,
                    //                   "unitOfMeasure": "Cases",
                    //                   "unitSize": "5"
                    //                 },
                    //                 "rejectionReason": "TemporarilyUnavailable"
                    //               }


                    itemAcknowledgements.add('acknowledgementCode', 'Rejected');
                    ItemQuantity.add('amount', (salesline.AmazorderedQuantity - salesline.Quantity));
                    ItemQuantity.add('unitOfMeasure', 'Eaches');
                    itemAcknowledgements.add('acknowledgedQuantity', ItemQuantity);
                    itemAcknowledgements.add('rejectionReason', 'TemporarilyUnavailable');
                    itemAcknowledgementsarray.add(itemAcknowledgements);
                    Clear(ItemQuantity);
                    clear(itemAcknowledgements);
                end;
                //  "itemAcknowledgements": [
                item.add('itemAcknowledgements', itemAcknowledgementsarray);
                itemarray.Add(item);
                clear(item);
                clear(ItemQuantity);
                clear(itemAcknowledgements);
                clear(itemAcknowledgementsarray);
                Clear(ItemQuantity);
            until salesline.Next() = 0;

        OrderAcknowledgement.Add('items', itemarray);
        OrderAcknowledgementArray.Add(OrderAcknowledgement);
        order.add('acknowledgements', OrderAcknowledgementArray);
        order.WriteTo(totextvar);

        // Create an outStream from the Blob, notice the encoding.
        TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);


        // From the same Blob, that now contains the XML document, create an inStr
        order.WriteTo(outStr);
        TempBlob.CreateInStream(inStr, TextEncoding::UTF8);

        // Save the data of the InStream as a file.
        if Amazsetup.testmode and GuiAllowed then begin
            fileName := 'Amaz_Acknowledge_message.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;

        exit(totextvar);

    end;

    Procedure makeJsonPayloadrestrictedDataToken(NordiskPartyid: code[10]; rMethod: text; rpath: text; rdataElements: list of [text]): text
    var
        Amazsetup: Record "Amazon Setup";
        Payload: JsonObject;
        restrictedResourcesArray: JsonArray;
        restrictedResources: JsonObject;
        TempBlob: Codeunit "Temp Blob";
        sellingParty: JsonObject;
        order: JsonObject;
        partyId: JsonObject;
        itemAcknowledgements: JsonObject;
        dataElements: JsonArray;

        outStr: OutStream;
        inStr: InStream;
        tdataElements: text;
        TempFile: File;
        fileName: Text;
        totextvar: text;
        itemrec: record item;
        Counter: integer;
        x: integer;
    begin
        Amazsetup.get(NordiskPartyid);
        restrictedResources.add('method', rMethod);
        restrictedResources.add('path', rpath);
        for x := 1 to rdataElements.Count() do
            dataElements.Add(rdataElements.Get(x));
        restrictedResources.add('dataElements', dataElements);
        restrictedResourcesarray.add(restrictedResources);
        clear(restrictedResources);
        order.add('targetApplication', Amazsetup.applicationID);
        order.add('restrictedResources', restrictedResourcesarray);
        order.WriteTo(totextvar);

        // Create an outStream from the Blob, notice the encoding.
        TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);

        // From the same Blob, that now contains the XML document, create an inStr
        order.WriteTo(outStr);
        TempBlob.CreateInStream(inStr, TextEncoding::UTF8);

        // Save the data of the InStream as a file.
        if Amazsetup.testmode and GuiAllowed then begin
            fileName := 'restrictedResources_message.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;

        exit(totextvar);

    end;

    procedure makeJsonPayloadInvoice(Sinv: record "Sales Invoice Header"; NordiskPartyid: code[10]): text
    var
        Amazsetup: Record "Amazon Setup";
        compinfo: record "Company Information";
        GLSetup: Record "General Ledger Setup";
        Custbillto: record customer;
        Payload: JsonObject;
        InvoiceArray: JsonArray;
        Invoice: JsonObject;
        invoiceTotal: JsonObject;
        amounttotal: JsonObject;
        item: JsonObject;
        salesline: record "Sales Invoice Line";
        itemarray: JsonArray;
        taxdetail: JsonObject;
        taxdetailarray: JsonArray;
        x: Integer;

        TempBlob: Codeunit "Temp Blob";
        sellingParty: JsonObject;
        FinalInvoice: JsonObject;
        partyId: JsonObject;
        itemAcknowledgements: JsonObject;
        itemAcknowledgementsarray: JsonArray;
        ItemQuantity: JsonObject;
        outStr: OutStream;
        inStr: InStream;
        TempFile: File;
        fileName: Text;
        totextvar: text;
        itemrec: record item;
        SalesInvoiceLine: record "Sales Invoice line";
        VATAmountLine2: Record "VAT Amount Line" temporary;
        CustAddressLine: Array[6] of text[100];
        CompAddressLine: Array[6] of text[100];
        tempdec: Decimal;
        tempint: integer;
    begin

        Amazsetup.get(NordiskPartyid);
        compinfo.get();
        CompAddressLine[1] := compinfo.Name;
        CompAddressLine[2] := compinfo.Address;
        CompAddressLine[3] := compinfo."Address 2";
        CompAddressLine[4] := compinfo."Post Code";
        CompAddressLine[5] := compinfo.City;
        CompAddressLine[6] := compinfo."Country/Region Code";


        GLSetup.get();
        Custbillto.get(Sinv."bill-to Customer No.");

        CustAddressLine[1] := Custbillto.Name;
        CustAddressLine[2] := Custbillto.Address;
        CustAddressLine[3] := Custbillto."Address 2";
        CustAddressLine[4] := Custbillto."Post Code";
        CustAddressLine[5] := Custbillto.City;
        CustAddressLine[6] := Custbillto."Country/Region Code";

        Invoice.add('invoiceType', 'Invoice');
        Invoice.add('id', Sinv."No.");
        Invoice.add('date', format(CreateDateTime(Sinv."Document Date", 120000T), 0, 9));
        Invoice.Add('remitToParty', MakePartyJsonObject(Amazsetup.ZyxelPartyid, compinfo."VAT Registration No.", CompAddressLine));
        Invoice.add('shipToParty', MakePartyJsonObject(CustNo2AmazonID(Sinv."Sell-to Customer No."), Custbillto."VAT Registration No.", CustAddressLine));
        Invoice.add('shipFromParty', MakePartyJsonObject(Amazsetup.ZyxelPartyid, compinfo."VAT Registration No.", CompAddressLine));
        Invoice.add('billToParty', MakePartyJsonObject(CustNo2AmazonID(Sinv."Sell-to Customer No."), Custbillto."VAT Registration No.", CustAddressLine));
        if Sinv."Currency Code" = '' then
            Sinv."Currency Code" := GLSetup."LCY Code";
        if Sinv."Currency Code" = '' then
            invoiceTotal.add('currencyCode', GLSetup."LCY Code")
        else
            invoiceTotal.add('currencyCode', Sinv."Currency Code");
        sinv.Calcfields("Amount Including VAT");
        invoiceTotal.add('amount', format(Sinv."Amount Including VAT", 0, 9));
        Invoice.add('invoiceTotal', invoiceTotal);

        //TaxDetails
        SalesInvoiceLine.setrange("Document No.", Sinv."No.");
        if SalesInvoiceLine.findset then
            repeat
                InsertVATAmountLine(VATAmountLine2, SalesInvoiceLine);
            until SalesInvoiceLine.next = 0;
        if VATAmountLine2.findset then begin
            repeat
                taxdetail.add('taxType', 'VAT');
                taxdetail.add('taxRate', format(VATAmountLine2."VAT %", 0, 9));
                clear(amounttotal);
                amounttotal.add('currencyCode', sinv."Currency Code");
                amounttotal.add('amount', format(VATAmountLine2."VAT Amount", 0, 9));
                taxdetail.add('taxAmount', amounttotal);
                clear(amounttotal);
                amounttotal.add('currencyCode', sinv."Currency Code");
                amounttotal.add('amount', format(VATAmountLine2."VAT Base", 0, 9));
                taxdetail.add('taxableAmount', amounttotal);
                taxdetailarray.Add(taxdetail);
                clear(taxdetail);

            until VATAmountLine2.next = 0;
            Invoice.Add('taxDetails', taxdetailarray);
        end;

        // MANGLER RESTEN
        Clear(taxdetailarray);
        clear(taxdetail);

        salesline.setrange("Document No.", sinv."No.");
        salesline.SetRange(type, salesline.type::Item);
        salesline.Setfilter(Amount, '<>0');
        if salesline.findset Then
            repeat
                x := x + 1;
                itemrec.get(salesline."No.");
                item.add('itemSequenceNumber', x);
                item.add('amazonProductIdentifier', Salesline."Item Reference No.");
                item.add('vendorProductIdentifier', itemrec.GTIN);
                evaluate(tempint, format(salesline.Quantity, 0, '<Integer>'));
                ItemQuantity.add('amount', tempint);

                ItemQuantity.add('unitOfMeasure', 'Eaches');
                item.add('invoicedQuantity', ItemQuantity);
                clear(amounttotal);
                amounttotal.add('currencyCode', sinv."Currency Code");
                amounttotal.add('amount', format(round(salesline.Amount / salesline.Quantity), 0, 9));


                item.add('netCost', amounttotal);
                item.add('purchaseOrderNumber', sinv.AmazonePoNo);

                // make taxdetails >>
                taxdetail.add('taxType', 'VAT');
                taxdetail.add('taxRate', format(salesline."VAT %", 0, 9));
                clear(amounttotal);
                amounttotal.add('currencyCode', sinv."Currency Code");
                amounttotal.add('amount', format(salesline."Amount Including VAT" - salesline.Amount, 0, 9));
                taxdetail.add('taxAmount', amounttotal);
                clear(amounttotal);
                amounttotal.add('currencyCode', sinv."Currency Code");
                amounttotal.add('amount', format(salesline."VAT Base Amount", 0, 9));
                taxdetail.add('taxableAmount', amounttotal);
                taxdetailarray.Add(taxdetail);
                clear(taxdetail);
                item.Add('taxDetails', taxdetailarray);
                Clear(taxdetailarray);
                itemarray.Add(item);
                clear(item);
                clear(ItemQuantity);
                clear(itemAcknowledgements);
            until salesline.Next() = 0;

        Invoice.Add('items', itemarray);
        InvoiceArray.Add(Invoice);
        FinalInvoice.add('invoices', InvoiceArray);
        FinalInvoice.WriteTo(totextvar);

        // Create an outStream from the Blob, notice the encoding.

        // Save the data of the InStream as a file.
        // if (userid in ['PGR 1', 'PGR', 'PGR_NAVKONSULENT.DK#EXT#']) and GuiAllowed then begin
        if GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            FinalInvoice.WriteTo(outStr);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := 'Amaz_Invoice_message.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;


        exit(totextvar);

    end;

    procedure MakePartyJsonObject(Partyid: code[10]; VatID: Code[100]; AddressLine: Array[6] of text[100]): JsonObject
    var
        Partytoken: JsonObject;
        taxRegistrationDetails: JsonObject;
        address: JsonObject;
        taxRegistrationDetailsArray: JsonArray;
    begin
        Partytoken.Add('partyId', Partyid);
        if AddressLine[1] <> '' then begin
            address.add('name', AddressLine[1]);
            address.add('addressLine1', AddressLine[2]);
            if AddressLine[3] <> '' then
                address.add('addressLine2', AddressLine[3]);
            address.add('city', AddressLine[5]);
            address.add('postalOrZipCode', AddressLine[4]);
            address.add('countryCode', AddressLine[6]);
            Partytoken.Add('address', address);
        end;
        if VatID <> '' then begin
            taxRegistrationDetails.add('taxRegistrationType', 'VAT');
            taxRegistrationDetails.add('taxRegistrationNumber', VatID);
            taxRegistrationDetailsArray.Add(taxRegistrationDetails);
            Partytoken.Add('taxRegistrationDetails', taxRegistrationDetailsArray);
        end;
        exit(Partytoken);
    end;


    procedure Refresh_LWA_Token(Partyid: code[10]): Text

    var
        client: HttpClient;
        cont: HttpContent;
        header: HttpHeaders;
        response: HttpResponseMessage;
        Jobject: JsonObject;
        tmpString: Text;
        TypeHelper: Codeunit "Type Helper";


        Client_ID: Text;
        Client_Secret: Text;
        grant_type: Text;
        refresh_token: Text[10000];
        ResponseText: Text;

        Amazsetup: record "Amazon Setup";
    begin
        Amazsetup.get(Partyid);
        Client_ID := Amazsetup.client_id;
        Client_Secret := Amazsetup.client_secret;
        grant_type := 'refresh_token';
        refresh_token := Amazsetup.Refresh_token;
        tmpString := 'client_id=' + TypeHelper.UrlEncode(Client_ID) +
        '&client_secret=' + TypeHelper.UrlEncode(Client_Secret) +
        '&refresh_token=' + TypeHelper.UrlEncode(refresh_token) +
        '&grant_type=' + TypeHelper.UrlEncode(grant_type);
        cont.WriteFrom(tmpString);
        cont.ReadAs(tmpString);
        cont.GetHeaders(header);
        header.Add('charset', 'UTF-8');
        header.Remove('Content-Type');
        header.Add('Content-Type', 'application/x-www-form-urlencoded');
        client.Post('https://api.amazon.com/auth/o2/token', cont, response);
        response.Content.ReadAs(ResponseText);
        if (response.IsSuccessStatusCode) then begin
            Message(ResponseText);
        end
        else
            Message(ResponseText);
    end;

    local procedure InsertVATAmountLine(var VATAmountLine2: Record "VAT Amount Line"; SalesInvoiceLine: Record "Sales Invoice Line")
    var

    begin

        VATAmountLine2.Init();
        VATAmountLine2."VAT Identifier" := SalesInvoiceLine."VAT Identifier";
        VATAmountLine2."VAT Calculation Type" := SalesInvoiceLine."VAT Calculation Type";
        VATAmountLine2."Tax Group Code" := SalesInvoiceLine."Tax Group Code";
        VATAmountLine2."VAT %" := SalesInvoiceLine."VAT %";
        VATAmountLine2."VAT Base" := SalesInvoiceLine.Amount;
        VATAmountLine2."Amount Including VAT" := SalesInvoiceLine."Amount Including VAT";
        VATAmountLine2."Line Amount" := SalesInvoiceLine."Line Amount";
        if SalesInvoiceLine."Allow Invoice Disc." then
            VATAmountLine2."Inv. Disc. Base Amount" := SalesInvoiceLine."Line Amount";
        VATAmountLine2."Invoice Discount Amount" := SalesInvoiceLine."Inv. Discount Amount";
        VATAmountLine2."VAT Clause Code" := SalesInvoiceLine."VAT Clause Code";
        VATAmountLine2.InsertLine();
    end;


    procedure OnetimeUpdateshipping()
    var
        Salesheader: record "Sales Header";
        Salesline: record "Sales Line";
    begin
        Salesheader.setrange("Document Type", Salesheader."Document Type"::Order);
        Salesheader.setrange(Status, Salesheader.Status::Open);
        Salesheader.setfilter(AmazonePoNo, '<>%1', '');
        if Salesheader.findset then
            repeat
                Salesheader."Order Date" := Salesheader."Shipment Date";

                Salesheader."VAT Reporting Date" := Salesheader."Shipment Date";
                Salesheader."Posting Date" := Salesheader."Shipment Date";
                Salesheader."Document Date" := Salesheader."Shipment Date";
                Salesheader."Requested Delivery Date" := Salesheader."Shipment Date";
                Salesheader.modify(false);
                salesline.setrange("Document Type", Salesheader."Document Type");
                salesline.setrange("Document No.", Salesheader."No.");
                Salesline.setfilter(Quantity, '<>0');
                if Salesline.FindSet() then
                    repeat
                        Salesline.Validate("Shipment Date", Salesheader."Shipment Date");
                        Salesline.Validate("Requested Delivery Date", Salesheader."Shipment Date");
                        Salesline.Modify(true);
                    until Salesline.Next() = 0;

            until Salesheader.Next() = 0;
    end;



    procedure GETAmazonOrderpackingSlips(var ResponseString: text; Partyid: code[10]; salesheader: record "Sales Header"): Boolean
    var

        Amazsetup: record "amazon Setup";
        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;

    begin
        Amazsetup.get(Partyid);

        IF GetnewToken(newtoken, Partyid) then begin
            httpcontent.GetHeaders(contentHeaders);
            contentHeaders.Clear();
            request.GetHeaders(contentHeaders);
            contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Add('Accept', 'application/json');
            request.SetRequestUri(StrSubstNo(Amazsetup.URL_packingSlips_order, salesheader.AmazonePoNo));
            request.Method := 'GET';

            if not (client.send(request, responseMessage)) then begin
                message('Url not working : ' + request.GetRequestUri);
                exit(false);
            end;

            if not (responseMessage.IsSuccessStatusCode()) then begin
                responseMessage.Content().ReadAs(content);
                ;

                Message('Status code: %1\Description: %2, (%3) %4 %5', responseMessage.HttpStatusCode(), responseMessage.ReasonPhrase(), content, newtoken, StrSubstNo(Amazsetup.URL_packingSlips_order, salesheader.AmazonePoNo));
                exit(false);
            end;

            responseMessage.Content().ReadAs(content);

            // Save the data of the InStream as a file.
            if Amazsetup.testmode and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon__%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            ResponseString := content;
            exit(true);
        end;
    end;

    procedure AllowReleaseamazonorder(SH: Record "Sales Header")
    var
        SL: Record "Sales Line";
        amazSetup: Record "Amazon Setup";
        Errorlabel: Label 'All items lines with qty from Amazon must have either rejected or accepted as status, see %1';
        Errorlabel2: Label 'One item must be accepted from Amazon';
        NotAllrejected: Boolean;
    begin
        if sh.AmazonePoNo <> '' then begin
            if amazSetup.get(sh.AmazonSellpartyid) then
                if amazSetup.OnlyReleaseafterStatus then begin
                    SL.setrange("Document No.", sh."No.");
                    SL.SetRange("Document Type", sh."Document Type");
                    SL.setrange(Type, SL.type::Item);
                    Sl.setfilter("No.", '<>%1', '');
                    IF SL.findset then
                        repeat
                            IF (SL.AmazacceptedQuantity = 0) and (Sl.AmazrejectedQuantity = 0) and (sl.AmazorderedQuantity <> 0) then begin
                                error(Errorlabel, sl."No.");
                            end;
                            if NOT (SL.AmazconfirmationStatus in ['', 'REJECTED']) then
                                NotAllrejected := true;
                        until SL.next = 0;
                    if not NotAllrejected then
                        error(Errorlabel2);
                end;
        end;
    end;


    procedure checksalesheaderforautoreject()
    var
        SH: Record "Sales Header";
        amazSetup: Record "Amazon Setup";
    begin

        amazSetup.SetRange(ActiveClient, true);
        amazSetup.setfilter(OnlyReleaseafterStatusvalue, '<>%1', '');
        if amazSetup.findset then
            repeat
                // RULE 1 - > 1 month to delivery 
                sh.setrange(AmazonSellpartyid, amazSetup.Code);
                sh.setrange("Document Type", sh."Document Type"::Order);
                sh.setfilter(AmazonePoNo, '<>%1', '');
                sh.setrange(Status, sh.status::Open);
                sh.setrange(AmazonpurchaseOrderState, 'OPEN');
                sh.setrange(AmazconfirmationStatus, amazSetup.OnlyReleaseafterStatusvalue);
                if sh.FindSet() then
                    repeat
                        if autorejectSalesheader(SH) then
                            commit();
                    until sh.next = 0;

                // Loop order for status update
                Commit();
                if sh.FindSet() then
                    repeat
                        UpdateAmazonstatus(SH);
                    until sh.next = 0;
                Commit();
                // RULE 2 - < 1000 EUR 
                if sh.FindSet() then
                    repeat
                        IF autorejectSalesheaderLowAmount(sh) then
                            Commit;
                    until sh.next = 0;
            until amazSetup.next = 0;

    end;

    procedure autorejectSalesheader(SH: Record "Sales Header"): boolean
    var
        SL: Record "Sales Line";
        amazSetup: Record "Amazon Setup";
    begin
        if (sh.AmazonePoNo <> '') and (Sh.Amazonfirstwindowdate <> 0D) then begin
            amazSetup.get(sh.AmazonSellpartyid);
            if amazSetup.AutorejectedFutureSOOver <> 0 then
                if (Sh.Amazonfirstwindowdate > (Sh.Amazonfirstwindowdate + amazSetup.AutorejectedFutureSOOver)) then begin
                    SL.setrange("Document No.", sh."No.");
                    SL.SetRange("Document Type", sh."Document Type");
                    SL.setrange(Type, SL.type::Item);
                    Sl.setfilter("No.", '<>%1', '');
                    IF SL.findset then
                        repeat
                            SL.validate(Quantity, 0);
                            SL.modifY()
                        until SL.next = 0;
                    IF SetAmazonOrderRejected(SH, amazSetup.Code) then
                        exit(true);
                end;

            exit(false)
        end;
    end;

    procedure autorejectSalesheaderLowAmount(SH: Record "Sales Header"): boolean
    var
        SL: Record "Sales Line";
        amazSetup: Record "Amazon Setup";
    begin
        if (sh.AmazonePoNo <> '') then begin
            amazSetup.get(sh.AmazonSellpartyid);
            if amazSetup.AutoRejectOrderbelowlcy > 0 then begin
                sh.CalcFields(Amount);
                if (Sh.amount < (amazSetup.AutoRejectOrderbelowlcy)) then begin
                    SL.setrange("Document No.", sh."No.");
                    SL.SetRange("Document Type", sh."Document Type");
                    SL.setrange(Type, SL.type::Item);
                    Sl.setfilter("No.", '<>%1', '');
                    IF SL.findset then
                        repeat
                            SL.validate(Quantity, 0);
                            SL.modifY()
                        until SL.next = 0;
                    IF SetAmazonOrderRejected(SH, amazSetup.Code) then
                        exit(true);
                end;

                exit(false)
            end;
        end;
    end;
    // AMAZON REST API >>

    // ZYXEL MARGIN REST API >>


    procedure ProcessMarginApproval(var MarginApproval: record "Margin Approval"; All: Boolean)
    var
        JsontextReply: text;
        Marginsetup: record "Amazon Setup";
        jsonarrayMain: JsonArray;
        TokenOrder: JsonToken;
        jsonTokenMain: JsonToken;
        jsonTokenorders: JsonToken;
        TokenValue: JsonToken;
        part_number: text[20];
        is_low_margin: text[10];
        entry_no: Integer;

    begin

        GetMarginSetup(Marginsetup, 'MARCHETST', 'MARCHEPRD');
        if SentMarginApproval(MarginApproval, Marginsetup, JsontextReply, All) then begin
            IF jsonTokenMain.ReadFrom(JsontextReply) then
                if jsonTokenMain.SelectToken('margincheckresult', jsonTokenorders) then begin
                    jsonarrayMain := jsonTokenorders.AsArray();
                    foreach TokenOrder in jsonarrayMain do begin
                        if TokenOrder.SelectToken('entry_no', TokenValue) then
                            entry_no := TokenValue.AsValue().AsInteger();
                        if all then
                            MarginApproval.get(entry_no);
                        if TokenOrder.SelectToken('part_number', TokenValue) then
                            EVALUATE(part_number, TokenValue.AsValue().AsText());
                        if TokenOrder.SelectToken('is_low_margin', TokenValue) then
                            EVALUATE(is_low_margin, TokenValue.AsValue().AsText());

                        MarginApproval.requeststatusDT := CurrentDateTime;
                        MarginApproval.requeststatus := MarginApproval.requeststatus::send;
                        MarginApproval.is_low_margin := is_low_margin;
                        MarginApproval.Status := MarginApproval.Status::WaitingRequest;
                        ;
                        IF part_number = MarginApproval."Item No." then begin
                            Case is_low_margin of

                                'N':
                                    begin
                                        MarginApproval.requeststatus := MarginApproval.requeststatus::closed;
                                        MarginApproval."Below Margin" := false;
                                        MarginApproval."Approved/Rejected by" := 'WS';
                                        MarginApproval.Status := MarginApproval.Status::Approved;
                                        MarginApproval.Setapprovedpricebookline(MarginApproval);

                                    end;
                                'Y':
                                    begin
                                        MarginApproval.requeststatus := MarginApproval.requeststatus::WaitingPrice;
                                        MarginApproval."Below Margin" := true;
                                        MarginApproval.Status := MarginApproval.Status::WaitingComment;
                                    end;

                            End;

                        end;
                        MarginApproval.Modify()


                    end;
                end;



        end;
    end;


    procedure ProcessPriceApproval(var MarginApproval: record "Margin Approval"; All: Boolean)
    var
        JsontextReply: text;
        Marginsetup: record "Amazon Setup";
        jsonarrayMain: JsonArray;
        TokenOrder: JsonToken;
        jsonTokenMain: JsonToken;
        jsonTokenorders: JsonToken;
        TokenValue: JsonToken;
        part_number: text[20];
        is_low_margin: text[10];
        entry_no: Integer;

    begin
        if MarginApproval.requeststatus <> MarginApproval.requeststatus::WaitingPrice then
            exit;

        GetMarginSetup(Marginsetup, 'PRICHETST', 'PRICHEPRD');

        if SentPriceApproval(MarginApproval, Marginsetup, JsontextReply, all) then begin
            IF jsonTokenMain.ReadFrom(JsontextReply) then
                if jsonTokenMain.SelectToken('result', jsonTokenorders) then begin
                    jsonarrayMain := jsonTokenorders.AsArray();
                    foreach TokenOrder in jsonarrayMain do begin
                        if TokenOrder.SelectToken('entry_no', TokenValue) then
                            entry_no := TokenValue.AsValue().AsInteger();
                        if all then
                            MarginApproval.get(entry_no);

                        MarginApproval.requeststatusDT := CurrentDateTime;
                        MarginApproval.requeststatus := MarginApproval.requeststatus::SendPrice;

                        MarginApproval.Status := MarginApproval.Status::WaitingApproval;
                        MarginApproval.Modify()

                    end;
                end;



        end;
    end;



    procedure ProcessOrderApproval(var MarginApproval: record "Margin Approval"; All: Boolean)
    var
        JsontextReply: text;
        Marginsetup: record "Amazon Setup";
        jsonarrayMain: JsonArray;
        TokenOrder: JsonToken;
        jsonTokenMain: JsonToken;
        jsonTokenorders: JsonToken;
        TokenValue: JsonToken;
        jsonvalue: JsonValue;
        part_number: text[20];
        is_low_margin: text[10];
        entry_no: integer;

    begin
        if MarginApproval.requeststatus <> MarginApproval.requeststatus::WaitingPrice then
            exit;

        GetMarginSetup(Marginsetup, 'ORDERTST', 'ORDERPRD');

        if SentOrderApproval(MarginApproval, Marginsetup, JsontextReply, All) then begin
            IF jsonTokenMain.ReadFrom(JsontextReply) then
                if jsonTokenMain.SelectToken('result', jsonTokenorders) then begin
                    jsonarrayMain := jsonTokenorders.AsArray();
                    foreach TokenOrder in jsonarrayMain do begin
                        //  if jsonTokenMain.SelectToken('status', jsonTokenorders) then begin
                        //    jsonvalue := jsonTokenorders.AsValue();
                        if TokenOrder.SelectToken('entry_no', TokenValue) then
                            entry_no := TokenValue.AsValue().AsInteger();
                        if all then
                            MarginApproval.get(entry_no);
                        if TokenOrder.SelectToken('status', TokenValue) then
                            if TokenValue.asValue.AsText().contains('received') then begin
                                MarginApproval.requeststatusDT := CurrentDateTime;
                                MarginApproval.requeststatus := MarginApproval.requeststatus::SendPrice;
                                MarginApproval.Status := MarginApproval.Status::WaitingApproval;
                                MarginApproval.Modify()
                            end;
                    end;
                end;
        end;
    end;


    procedure SentMarginApproval(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"; var replytext: text; All: Boolean): Boolean
    var

        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;
    begin
        if all then
            temptext := makeAllMarginApprovalXml(Marginsetup)
        else
            temptext := makeMarginApprovalXml(MarginApproval, Marginsetup);
        if temptext <> '' then begin
            httpcontent.writefrom(temptext);
            httpcontent.GetHeaders(contentHeaders);
            // contentHeaders.Add('Accept', 'application/json');
            // contentHeaders.Clear();
            // request.GetHeaders(contentHeaders);
            //  request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET, Amazsetup.URL_PO_GET_status));
            // request.Method := 'GET';
            HttpContent.GetHeaders(contentHeaders);
            //   contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Remove('Content-Type');
            contentHeaders.Add('Content-Type', 'application/json');
            // contentHeaders.Add('Content-Length', format(StrLen(temptext)));

            if not (client.post(marginsetup."Token endpoint", HttpContent, httpResponse)) then begin
                Message('Url not workign : %1 %2 %3', marginsetup."Token endpoint", httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
                exit(false);
            end;
            if not (httpResponse.IsSuccessStatusCode()) then begin
                httpResponse.Content().ReadAs(content);
                Message('Status code: %1\Description: %2, (%3) %4 %5', httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), copystr(content, 1, 512), marginsetup."Token endpoint", temptext);
                exit(false);
            end;

            // TEMP TEST >>
            httpResponse.Content().ReadAs(content);
            replytext := content;
            // Save the data of the InStream as a file.
            if (Marginsetup.testmode) and GuiAllowed then begin
                message('ok: %1', copystr(content, 1, 512));
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content + ' ' + temptext);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon_inv_%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            // TEMP TEST >>
            exit(true);
        end;
    end;

    procedure makeAllMarginApprovalXml(Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        MarginApproval: record "Margin Approval";
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);


        // loop >>
        MarginApproval.setrange(Status, MarginApproval.Status::New);
        marginapproval.setrange(requeststatus, marginapproval.requeststatus::new);
        if marginapproval.findset() then
            repeat
                Clear(margin_info);
                margin_info.add('entry_no', MarginApproval."Entry No.");
                margin_info.add('part_number', MarginApproval."Item No.");
                tempcurr := '';

                case MarginApproval."Source Type" of
                    MarginApproval."Source Type"::Sales:
                        begin
                            if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then
                                tempcurr := Salesline."Currency Code"
                        end;
                    MarginApproval."Source Type"::"Price Book":
                        begin
                            if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then
                                tempcurr := Priceline."Currency Code";
                        end;
                end;
                if tempcurr = '' then
                    tempcurr := glsetup."LCY Code";
                margin_info.add('currency', tempcurr);
                margin_info.add('selling_price', MarginApproval."Unit Price");
                margin_infoArray.add(margin_info);
            // loop >>

            until marginapproval.next = 0;

        totalDoc.add('margincheck', margin_infoArray);
        // totalDoc.add('fulfillment', fulfillment);
        totalDoc.WriteTo(totextvar);
        // Save the data of the InStream as a file.
        if (Marginsetup.testmode) and GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            outStr.WriteText(totextvar);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := 'Shopify_postfulfillment.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;
        exit(totextvar);
    end;

    procedure makeMarginApprovalXml(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        // Testfil
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);
        // loop >>
        margin_info.add('entry_no', MarginApproval."Entry No.");
        margin_info.add('part_number', MarginApproval."Item No.");
        tempcurr := '';

        case MarginApproval."Source Type" of
            MarginApproval."Source Type"::Sales:
                begin
                    if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then
                        tempcurr := Salesline."Currency Code"
                end;
            MarginApproval."Source Type"::"Price Book":
                begin
                    if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then
                        tempcurr := Priceline."Currency Code";
                end;
        end;
        if tempcurr = '' then
            tempcurr := glsetup."LCY Code";
        margin_info.add('currency', tempcurr);
        margin_info.add('selling_price', MarginApproval."Unit Price");
        margin_infoArray.add(margin_info);
        // loop >>
        totalDoc.add('margincheck', margin_infoArray);

        totalDoc.WriteTo(totextvar);
        // Save the data of the InStream as a file.
        if (Marginsetup.testmode) and GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            outStr.WriteText(totextvar);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := 'Margin_Check.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;
        exit(totextvar);
    end;


    procedure SentPriceApproval(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"; var replytext: text; All: Boolean): Boolean
    var

        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;
    begin
        if all then
            temptext := makePriceApprovalXmlAll(MarginApproval, Marginsetup)
        else
            temptext := makePriceApprovalXml(MarginApproval, Marginsetup);
        if temptext <> '' then begin
            httpcontent.writefrom(temptext);
            httpcontent.GetHeaders(contentHeaders);
            // contentHeaders.Add('Accept', 'application/json');
            // contentHeaders.Clear();
            // request.GetHeaders(contentHeaders);
            //  request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET, Amazsetup.URL_PO_GET_status));
            // request.Method := 'GET';
            HttpContent.GetHeaders(contentHeaders);
            //   contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Remove('Content-Type');
            contentHeaders.Add('Content-Type', 'application/json');
            // contentHeaders.Add('Content-Length', format(StrLen(temptext)));

            if not (client.post(marginsetup."Token endpoint", HttpContent, httpResponse)) then begin
                Message('Url not workign : %1 %2 %3', marginsetup."Token endpoint", httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
                exit(false);
            end;
            if not (httpResponse.IsSuccessStatusCode()) then begin
                httpResponse.Content().ReadAs(content);
                Message('Status code: %1\Description: %2, (%3) %4 %5', httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), copystr(content, 1, 512), marginsetup."Token endpoint", temptext);
                exit(false);
            end;

            // TEMP TEST >>
            httpResponse.Content().ReadAs(content);
            replytext := content;
            // Save the data of the InStream as a file.
            if (Marginsetup.testmode) and GuiAllowed then begin
                message('ok: %1', copystr(content, 1, 512));
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content + ' ' + temptext);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Amazon_inv_%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            // TEMP TEST >>
            exit(true);
        end;
    end;

    procedure SentOrderApproval(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"; var replytext: text; All: Boolean): Boolean
    var

        Httpcontent: HttpContent;
        contentHeaders: HttpHeaders;
        request: HttpRequestMessage;
        responseMessage: HttpResponseMessage;
        httpResponse: HttpResponseMessage;
        client: HttpClient;
        content: Text;
        url: Text;
        token: JsonToken;
        token2: JsonToken;
        JSonArray: JsonArray;
        tiPartNumber: text;
        quantity: Decimal;
        newtoken: text;
        // test
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        temptext: text;
    begin
        if all then
            temptext := makeOrderApprovalXmlAll(MarginApproval, Marginsetup)
        else
            temptext := makeOrderApprovalXml(MarginApproval, Marginsetup);
        if temptext <> '' then begin
            httpcontent.writefrom(temptext);
            httpcontent.GetHeaders(contentHeaders);
            // contentHeaders.Add('Accept', 'application/json');
            // contentHeaders.Clear();
            // request.GetHeaders(contentHeaders);
            //  request.SetRequestUri(StrSubstNo(Amazsetup.URL_PO_GET, Amazsetup.URL_PO_GET_status));
            // request.Method := 'GET';
            HttpContent.GetHeaders(contentHeaders);
            //   contentHeaders.Add('x-amz-access-token', newtoken);
            contentHeaders.Remove('Content-Type');
            contentHeaders.Add('Content-Type', 'application/json');
            // contentHeaders.Add('Content-Length', format(StrLen(temptext)));

            if not (client.post(marginsetup."Token endpoint", HttpContent, httpResponse)) then begin
                Message('Url not workign : %1 %2 %3', marginsetup."Token endpoint", httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
                exit(false);
            end;
            if not (httpResponse.IsSuccessStatusCode()) then begin
                httpResponse.Content().ReadAs(content);
                Message('Status code: %1\Description: %2, (%3) %4 %5', httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), copystr(content, 1, 512), marginsetup."Token endpoint", temptext);
                exit(false);
            end;

            // TEMP TEST >>
            httpResponse.Content().ReadAs(content);
            replytext := content;
            // Save the data of the InStream as a file.
            if (Marginsetup.testmode) and GuiAllowed then begin
                message('ok: %1', copystr(content, 1, 512));
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(content + ' ' + temptext);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := StrSubstNo('Order_margin_arppovalv_%1_.txt', format(responseMessage.HttpStatusCode()));
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
            // TEMP TEST >>
            exit(true);
        end;
    end;

    procedure makePriceApprovalXml(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        Customer: record Customer;
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        // Testfil
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);
        if (MarginApproval."Customer No." <> '') and (MarginApproval."Customer Name" = '') then
            if customer.get(MarginApproval."Customer No.") then
                MarginApproval."Customer Name" := Customer.Name;
        if MarginApproval."Customer Name" = '' then
            MarginApproval."Customer Name" := 'Zyxel pricelist';

        totalDoc.add('customer_name', MarginApproval."Customer Name");
        // loop >>
        margin_info.add('entry_no', MarginApproval."Entry No.");
        margin_info.add('part_number', MarginApproval."Item No.");
        tempcurr := '';

        case MarginApproval."Source Type" of
            MarginApproval."Source Type"::Sales:
                begin
                    if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then
                        tempcurr := Salesline."Currency Code"
                end;
            MarginApproval."Source Type"::"Price Book":
                begin
                    if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then
                        tempcurr := Priceline."Currency Code";
                end;
        end;
        if tempcurr = '' then
            tempcurr := glsetup."LCY Code";
        margin_info.add('currency', tempcurr);
        margin_info.add('selling_price', MarginApproval."Unit Price");
        margin_info.Add('comment', MarginApproval."User Comment");
        margin_infoArray.add(margin_info);
        // loop >>
        totalDoc.add('priceapprovereq', margin_infoArray);
        totalDoc.WriteTo(totextvar);
        // Save the data of the InStream as a file.
        if (Marginsetup.testmode) and GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            outStr.WriteText(totextvar);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := 'Margin_approval.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;
        exit(totextvar);
    end;

    procedure makePriceApprovalXmlAll(MarginApprovalfilter: record "Margin Approval"; Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        Customer: record Customer;
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        // Testfil
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        tempQty: Integer;
        MarginApproval: record "Margin Approval";
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);

        marginapproval.setrange("Source Type", marginapproval."Source Type"::"Price Book");
        marginapproval.setrange(requeststatus, marginapproval.requeststatus::WaitingPrice);
        MarginApproval.SetRange(Status, MarginApproval.Status::ReadyComment);
        MarginApproval.setrange("Source No.", MarginApprovalfilter."Source No.");
        MarginApproval.setrange("Customer No.", MarginApprovalfilter."Customer No.");
        marginapproval.setfilter("User Comment", '<>%1', '');
        if marginapproval.findset() then begin
            if (MarginApproval."Customer No." <> '') and (MarginApproval."Customer Name" = '') then
                if customer.get(MarginApproval."Customer No.") then
                    MarginApproval."Customer Name" := Customer.Name;
            if MarginApproval."Customer Name" = '' then
                MarginApproval."Customer Name" := 'Zyxel pricelist';

            totalDoc.add('customer_name', MarginApproval."Customer Name");
            // loop >>
            repeat
                clear(margin_info);
                margin_info.add('entry_no', MarginApproval."Entry No.");
                margin_info.add('part_number', MarginApproval."Item No.");
                tempcurr := '';
                tempQty := 0;
                case MarginApproval."Source Type" of
                    MarginApproval."Source Type"::Sales:
                        begin
                            if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then begin
                                tempcurr := Salesline."Currency Code";
                                tempQty := round(Salesline.Quantity, 1, '>') div 1;
                            end;
                        end;
                    MarginApproval."Source Type"::"Price Book":
                        begin
                            if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then begin
                                tempcurr := Priceline."Currency Code";
                                tempQty := 1;
                            end;
                        end;
                end;
                if tempcurr = '' then
                    tempcurr := glsetup."LCY Code";
                margin_info.add('currency', tempcurr);
                margin_info.add('qty', tempQty);
                margin_info.add('selling_price', MarginApproval."Unit Price");
                margin_info.Add('comment', MarginApproval."User Comment");
                //qty
                margin_infoArray.add(margin_info);
            until marginapproval.next = 0;
            // loop >>
            totalDoc.add('priceapprovereq', margin_infoArray);

            totalDoc.WriteTo(totextvar);
            // Save the data of the InStream as a file.
            if (Marginsetup.testmode) and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(totextvar);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := 'Margin_approval.txt';
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
        end;
        exit(totextvar);
    end;


    procedure makeOrderApprovalXml(MarginApproval: record "Margin Approval"; Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        Customer: record Customer;
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        // Testfil
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        tempqty: integer;
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);
        if (MarginApproval."Customer No." <> '') and (MarginApproval."Customer Name" = '') then
            if customer.get(MarginApproval."Customer No.") then
                MarginApproval."Customer Name" := Customer.Name;
        if MarginApproval."Customer Name" = '' then
            MarginApproval."Customer Name" := 'Zyxel pricelist';

        totalDoc.add('customer_name', MarginApproval."Customer Name");
        totalDoc.add('sales_order_number', MarginApproval."Source No.");
        // loop >>
        margin_info.add('entry_no', MarginApproval."Entry No.");
        margin_info.add('line_number', MarginApproval."Source Line No.");
        margin_info.add('part_number', MarginApproval."Item No.");
        tempcurr := '';

        case MarginApproval."Source Type" of
            MarginApproval."Source Type"::Sales:
                begin
                    if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then begin
                        tempcurr := Salesline."Currency Code";
                        tempQty := round(Salesline.Quantity, 1, '>') div 1;
                    end;

                end;
            MarginApproval."Source Type"::"Price Book":
                begin
                    if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then
                        tempcurr := Priceline."Currency Code";
                    tempqty := 1;
                end;
        end;
        if tempcurr = '' then
            tempcurr := glsetup."LCY Code";
        margin_info.add('currency', tempcurr);
        margin_info.add('selling_price', MarginApproval."Unit Price");
        margin_info.add('qty', tempqty);
        margin_info.Add('comment', MarginApproval."User Comment");
        margin_infoArray.add(margin_info);
        // loop >>
        totalDoc.add('orderapprovereq', margin_infoArray);
        totalDoc.WriteTo(totextvar);
        // Save the data of the InStream as a file.
        if (Marginsetup.testmode) and GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            outStr.WriteText(totextvar);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := 'Margin_approval.txt';
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;
        exit(totextvar);
    end;

    procedure makeOrderApprovalXmlAll(MarginApprovalFilter: record "Margin Approval"; Marginsetup: record "amazon Setup"): Text
    var
        totalDoc: JsonObject;
        totextvar: Text;
        margin_info: JsonObject;
        margin_infoArray: JsonArray;
        Salesline: record "Sales Line";
        Priceline: record "Price List Line";
        Customer: record Customer;
        tempcurr: code[3];
        glsetup: record "General Ledger Setup";
        // Testfil
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        filename: text;
        tempqty: integer;
        MarginApproval: record "Margin Approval";
    begin
        glsetup.get();
        totalDoc.add('token', Marginsetup.client_secret);
        totalDoc.add('company', Marginsetup.ApiCompanyname);
        marginapproval.setrange("Source Type", marginapproval."Source Type"::Sales);
        marginapproval.setrange(requeststatus, marginapproval.requeststatus::WaitingPrice);
        MarginApproval.setrange(status, MarginApproval.Status::ReadyComment);
        MarginApproval.setrange("Source No.", MarginApprovalfilter."Source No.");
        marginapproval.setfilter("User Comment", '<>%1', '');
        if marginapproval.findset() then begin

            if (MarginApproval."Customer No." <> '') and (MarginApproval."Customer Name" = '') then
                if customer.get(MarginApproval."Customer No.") then
                    MarginApproval."Customer Name" := Customer.Name;
            if MarginApproval."Customer Name" = '' then
                MarginApproval."Customer Name" := 'Zyxel pricelist';

            totalDoc.add('customer_name', MarginApproval."Customer Name");
            totalDoc.add('sales_order_number', MarginApproval."Source No.");
            // loop >>
            repeat
                clear(margin_info);
                margin_info.add('entry_no', MarginApproval."Entry No.");
                margin_info.add('line_number', MarginApproval."Source Line No.");
                margin_info.add('part_number', MarginApproval."Item No.");
                tempcurr := '';

                case MarginApproval."Source Type" of
                    MarginApproval."Source Type"::Sales:
                        begin
                            if Salesline.get(MarginApproval."Sales Document Type", MarginApproval."Source No.", MarginApproval."Source Line No.") then begin
                                tempcurr := Salesline."Currency Code";
                                tempQty := round(Salesline.Quantity, 1, '>') div 1;
                            end;
                        end;
                    MarginApproval."Source Type"::"Price Book":
                        begin
                            if Priceline.get(MarginApproval."Source No.", MarginApproval."Source Line No.") then
                                tempcurr := Priceline."Currency Code";
                            tempqty := 1;
                        end;
                end;
                if tempcurr = '' then
                    tempcurr := glsetup."LCY Code";
                margin_info.add('currency', tempcurr);
                margin_info.add('selling_price', MarginApproval."Unit Price");
                margin_info.add('qty', tempqty);

                margin_info.Add('comment', MarginApproval."User Comment");
                margin_infoArray.add(margin_info);
            until MarginApproval.next = 0;
            // loop >>
            totalDoc.add('orderapprovereq', margin_infoArray);
            totalDoc.WriteTo(totextvar);
            // Save the data of the InStream as a file.
            if (Marginsetup.testmode) and GuiAllowed then begin
                TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
                outStr.WriteText(totextvar);
                TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
                fileName := 'margin_approval.txt';
                File.DownloadFromStream(inStr, 'Export', '', '', fileName);
            end;
        end;
        exit(totextvar);
    end;


    Procedure checkandSetMarginApproval(var PriceListLine: Record "Price List Line"; var IsHandled: Boolean; set2Send: boolean)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
        x: integer;
    begin
        if PriceListLine."Amount Type" = PriceListLine."Amount Type"::Discount then
            exit;
        if PriceListLine.Status = PriceListLine.Status::SystemSkip then begin
            PriceListLine.Status := PriceListLine.Status::Inactive;
            
            exit;
        end;

        salessetup.get();
        if MarginApproval.MarginApprovalActive() and MarginItemShouldApproves(PriceListLine."Product No.") then begin
            MarginApproval.setrange("Source Type", MarginApproval."Source Type"::"Price Book");
            MarginApproval.setrange("Source No.", PriceListLine."Price List Code");
            MarginApproval.setrange("Source Line No.", PriceListLine."Line No.");
            MarginApproval.setrange(Status, MarginApproval.Status::Approved);
            if MarginApproval.IsEmpty then begin
                MarginApproval.setrange(Status);
                if MarginApproval.findset then begin
                    if (MarginApproval."Item No." <> PriceListLine."Product No.") OR
                       (MarginApproval."Currency Code" <> PriceListLine."Currency Code") or
                       (MarginApproval."Unit Price" <> PriceListLine."Unit Price") or
                       (MarginApproval."Customer No." <> PriceListLine."Assign-to No.") then begin
                        if set2send then
                            MarginApproval.Status := MarginApproval.Status::New
                        else
                            MarginApproval.Status := MarginApproval.Status::Waiting;
                        MarginApproval.requeststatus := MarginApproval.requeststatus::new;
                        MarginApproval.Validate("Customer No.", PriceListLine."Assign-to No.");
                        MarginApproval.Validate("Item No.", PriceListLine."Product No.");
                        MarginApproval.Validate("Unit Price", PriceListLine."Unit Price");
                        MarginApproval.Validate("Currency Code", PriceListLine."Currency Code");
                        MarginApproval.Modify(false);
                        PriceListLine.Status := PriceListLine.Status::WaitingApproval;
                        IsHandled := true;
                    end else begin
                        // PriceListLine.Status := PriceListLine.Status::Active;
                        IsHandled := true;
                    end;
                end else begin
                    if MarginApproval.MarginApproved(MarginApproval."Source Type"::"Price Book", MarginApproval."Sales Document Type"::Quote, PriceListLine."Price List Code", PriceListLine."line no.", PriceListLine."Assign-to No.", PriceListLine."Product No.", PriceListLine."Currency Code", PriceListLine."Unit Price", MarginApproval."Entry No.", set2Send) then begin
                        PriceListLine.Status := PriceListLine.Status::WaitingApproval;
                    end;
                    IsHandled := true;
                end;
                PriceListLine.modify(false);//temp
            end ELSE begin
                if MarginApproval.findset then begin
                    if (MarginApproval."Item No." <> PriceListLine."Product No.") OR
                       (MarginApproval."Currency Code" <> PriceListLine."Currency Code") or
                       (MarginApproval."Unit Price" <> PriceListLine."Unit Price") or
                       (MarginApproval."Customer No." <> PriceListLine."Assign-to No.") then begin
                        if set2send then
                            MarginApproval.Status := MarginApproval.Status::New
                        else
                            MarginApproval.Status := MarginApproval.Status::Waiting;
                        MarginApproval."User Name" := UserId;
                        MarginApproval.requeststatus := MarginApproval.requeststatus::new;
                        MarginApproval.Validate("Customer No.", PriceListLine."Assign-to No.");
                        MarginApproval.Validate("Item No.", PriceListLine."Product No.");
                        MarginApproval.Validate("Unit Price", PriceListLine."Unit Price");
                        MarginApproval.Validate("Currency Code", PriceListLine."Currency Code");
                        MarginApproval.Modify(false);
                        PriceListLine.Status := PriceListLine.Status::WaitingApproval;
                        IsHandled := true;
                        PriceListLine.modify(false);//temp
                    end else begin
                        //   PriceListLine.Status := PriceListLine.Status::Active;
                        IsHandled := true;
                        PriceListLine.modify(false);//temp
                    end;

                end;
            end
        end;
    end;

    procedure MarginSOItemShouldApproves(SL: record "Sales Line"): Boolean
    var
        cust: record Customer;
    begin
        if SL.Type <> sl.type::Item then
            exit(false);

        // Sample
        if cust.get(sl."Sell-to Customer No.") then
            if cust."Sample Account" then
                Exit(false);

        // over shipment 


        // rework (hide)
        if sl."Hide Line" then
            exit(false);

        // Item
        if not MarginItemShouldApproves(sl."No.") then
            exit(false);

        exit(true);
    end;

    procedure MarginItemShouldApproves(ItemNo: code[20]): Boolean;
    var
        item: record Item;
        ppsetup: record "Purchases & Payables Setup";
        Purchaseprice: record "Price List Line";
    begin
        if not item.get(ItemNo) then
            exit(false);

        // NON-inventory (service)
        if item.Type IN [item.Type::"Non-Inventory", item.Type::Service] then
            exit(false);

        // HQ (Last) If not
        Purchaseprice.setrange("Price Type", Purchaseprice."Price Type"::Purchase);
        Purchaseprice.setrange("Source Type", Purchaseprice."Source Type"::Vendor);
        Purchaseprice.setrange("Source No.", ppsetup.CostPriceVendorno);
        Purchaseprice.setrange("Asset Type", Purchaseprice."Asset Type"::Item);
        Purchaseprice.setrange("Asset No.", ItemNo);
        if not Purchaseprice.FindSet() then
            if not (format(item."SBU Company").Contains('HQ')) then
                if not (format(item."Part Number Type").Contains('HQ')) then  // change to P&P setup
                    EXIT(FALSE);
        exit(true);
    end;


    // event >>
    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeVerify', '', false, false)]
    local procedure OnBeforeVerify(var PriceListLine: Record "Price List Line"; var IsHandled: Boolean)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
        x: integer;
    begin
        checkandSetMarginApproval(PriceListLine, IsHandled, false);
    end;


    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnAfterModifyEvent', '', false, false)]
    local procedure OnAfterModifyEvent(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; RunTrigger: Boolean)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
        x: integer;
        tempboolean: Boolean;
    begin

        if (rec."Unit Price" <> xRec."Unit Price") and not rec.IsTemporary then
            checkandSetMarginApproval(rec, tempboolean, false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnAfterValidateEvent', 'Status', false, false)]

    local procedure OnAfterValidateStatusPriceListline(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; CurrFieldNo: Integer)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
    begin

    end;
    //end;



    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeValidateEvent', 'Unit price', false, false)]

    local procedure OnBeforeValidateUniPricePriceListline(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; CurrFieldNo: Integer)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
    begin
        if (rec."Unit Price" <> xRec."Unit Price") and (rec.Status = rec.Status::WaitingApproval) then
            rec.Status := rec.Status::draft;
    end;


    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeValidateEvent', 'Product No.', false, false)]

    local procedure OnBeforeValidateProductNoPriceListline(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; CurrFieldNo: Integer)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
    begin
        if (rec."Product No." <> xRec."Product No.") and (rec.Status = rec.Status::WaitingApproval) then
            rec.Status := rec.Status::draft;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeValidateEvent', 'Currency Code', false, false)]

    local procedure OnBeforeValidateCurrencyCidePriceListline(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; CurrFieldNo: Integer)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
    begin
        if (rec."Currency Code" <> xRec."Currency Code") and (rec.Status = rec.Status::WaitingApproval) then
            rec.Status := rec.Status::draft;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeValidateEvent', 'Assign-to No.', false, false)]

    local procedure OnBeforeValidateAssigntoNoPriceListline(var Rec: Record "Price List Line"; var xRec: Record "Price List Line"; CurrFieldNo: Integer)
    var
        salessetup: Record "Sales & Receivables Setup";
        MarginApproval: record "Margin Approval";
    begin
        if (rec."Assign-to No." <> xRec."Assign-to No.") and (rec.Status = rec.Status::WaitingApproval) then
            rec.Status := rec.Status::draft;
    end;


    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Price List Management", 'OnBeforeResolveDuplicatePrices', '', false, false)]

    local procedure OnBeforeResolveDuplicatePrices(PriceListHeader: Record "Price List Header"; var Resolved: Boolean; var IsHandled: Boolean)
    var
        salessetup: Record "Sales & Receivables Setup";
    begin
        salessetup.get();
        if salessetup."Margin Approval" <> salessetup."Margin Approval"::inActive then begin
            IsHandled := true;
            resolved := true;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Price List header", 'OnUpdateStatusOnBeforeConfirmStatus', '', false, false)]

    local procedure OnUpdateStatusOnBeforeConfirmStatus(PriceListHeader: Record "Price List Header"; Updated: Boolean; var Confirmed: Boolean; var IsHandled: Boolean)
    var
        salessetup: Record "Sales & Receivables Setup";
        PriceListLine: record "Price List Line";
        ConfirmManagement: Codeunit "Confirm Management";

        StatusUpdateQst: Label 'Do you want to update status to %1?', Comment = '%1 - status value: Draft, Active, or Inactive';
    begin
        salessetup.get();
        if salessetup."Margin Approval" <> salessetup."Margin Approval"::inActive then begin
            PriceListLine.SetRange("Price List Code", PriceListHeader.Code);
            PriceListLine.setfilter(Status, '<>%1', Pricelistline.Status::WaitingApproval);
            IsHandled := true;
            Confirmed := false;
            Updated := true;
            if ConfirmManagement.GetResponseOrDefault(StrSubstNo(StatusUpdateQst, PriceListHeader.Status), true) then begin
                PriceListLine.ModifyAll(Status, PriceListHeader.Status);
                PriceListHeader.modify(false);
            end else
                Updated := false;
        end;
    end;

    // ZYXEL MARGIN REST API<<
    // Price list import >>
    procedure PricelistupdatefromExcel(PriceListHeader: Record "Price List Header")
    var

        TempExcelBuffer: record "Excel Buffer" temporary;
        FileName: text[250];
        SheetName: text[250];
        UploadExcelMsg: Label 'Select fil';
        NoFileFoundMsg: Label 'Fil error';


        FileMgt: Codeunit "File Management";
        IStream: InStream;
        FromFile: Text[100];
        dialogmgt: Codeunit "Progress Dialog";
        lastrow: Integer;

        Itemno: code[20];
        currcode: code[10];
        custcode: code[20];
        Custype: Code[20];
        MoU: code[10];
        startdate: date;
        enddata: date;
        Unitprice: Decimal;
        minQty: Decimal;

    begin
        // load
        UploadIntoStream(UploadExcelMsg, '', '', FromFile, IStream);
        if FromFile <> '' then begin
            FileName := FileMgt.GetFileName(FromFile);
            SheetName := TempExcelBuffer.SelectSheetsNameStream(IStream);
        end else
            Error(NoFileFoundMsg);
        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        TempExcelBuffer.OpenBookStream(IStream, SheetName);
        TempExcelBuffer.ReadSheet();

        // Process
        TempExcelBuffer.Setfilter("Row No.", '>%1', 1);
        dialogmgt.OpenCopyCountMax('processing', TempExcelBuffer.Count);
        if TempExcelBuffer.findset then begin
            if lastrow = 0 then
                lastrow := TempExcelBuffer."Row No.";
            repeat
                dialogmgt.UpdateCopyCount();
                if lastrow <> TempExcelBuffer."Row No." then begin
                    insertValueandValidatepriceline(PriceListHeader, Itemno, currcode, startdate, enddata, Unitprice, custcode, Custype, MoU, minQty);
                    Itemno := '';
                    currcode := '';
                    custcode := '';
                    MoU := '';
                    Custype := '';
                    startdate := 0D;
                    enddata := 0D;
                    Unitprice := 0;
                    minQty := 0;
                    lastrow := TempExcelBuffer."Row No.";
                end;
                case TempExcelBuffer."Column No." of
                    1:
                        evaluate(Itemno, TempExcelBuffer."Cell Value as Text");
                    2:
                        evaluate(currcode, TempExcelBuffer."Cell Value as Text");
                    3:
                        evaluate(startdate, TempExcelBuffer."Cell Value as Text");
                    4:
                        evaluate(enddata, TempExcelBuffer."Cell Value as Text");
                    5:
                        evaluate(Unitprice, TempExcelBuffer."Cell Value as Text");
                    6:
                        Evaluate(custcode, TempExcelBuffer."Cell Value as Text");
                    7:
                        Evaluate(Custype, TempExcelBuffer."Cell Value as Text");
                    8:
                        Evaluate(MoU, TempExcelBuffer."Cell Value as Text");
                    9:
                        Evaluate(minQty, TempExcelBuffer."Cell Value as Text");

                end;
            until TempExcelBuffer.next = 0;
            insertValueandValidatepriceline(PriceListHeader, Itemno, currcode, startdate, enddata, Unitprice, custcode, Custype, MoU, minQty);

        end;


    end;

    procedure insertValueandValidatepriceline(PriceListHeader: Record "Price List Header"; Itemno: code[20]; currcode: code[10]; startdate: date; enddata: date; Unitprice: Decimal; Custcode: code[20]; Custtype: code[20]; UoM: Code[10]; minQty: Decimal)
    var
        Pricelistline: record "Price List Line";
        Salessetup: Record "Sales & Receivables Setup";
        X: Integer;
    begin
        Salessetup.get();
        Pricelistline.setrange("Price List Code", PriceListHeader.code);
        if Pricelistline.findlast then
            x := X + 10000 + Pricelistline."Line No.";

        Pricelistline.init;
        Pricelistline.VALIDATE("Price List Code", PriceListHeader.Code);
        Pricelistline.VALIDATE("Line No.", X);
        Pricelistline.Insert(true);
        Pricelistline.Validate("Source Type", PriceListHeader."Source Type");
        Pricelistline.Validate("Source No.", PriceListHeader."Source No.");
        Pricelistline.Validate("Parent Source No.", PriceListHeader."Parent Source No.");
        Pricelistline.Validate("Source ID", PriceListHeader."Source ID");
        Pricelistline.Validate("Allow Invoice Disc.", true);
        Pricelistline.Validate("Allow Line Disc.", true);
        Case Custtype OF
            'ALL':
                Pricelistline.Validate("Source Type", Pricelistline."Source Type"::"All Customers");
            'CUST':
                Pricelistline.Validate("Source Type", Pricelistline."Source Type"::Customer);
            'PRICE':
                Pricelistline.Validate("Source Type", Pricelistline."Source Type"::"Customer Price Group");
            'DISC':
                Pricelistline.Validate("Source Type", Pricelistline."Source Type"::"Customer Disc. Group");
        End;

        Pricelistline.Validate("Assign-to No.", custcode);

        //Pricelistline.Validate("Assign-to Parent No.", PriceListHeader."Assign-to Parent No.");
        if PriceListHeader."VAT Bus. Posting Gr. (Price)" <> '' then
            Pricelistline.validate("VAT Bus. Posting Gr. (Price)", PriceListHeader."VAT Bus. Posting Gr. (Price)");
        Pricelistline."Amount Type" := Pricelistline."Amount Type"::Price;
        Pricelistline.VALIDATE("Asset No.", Itemno);
        Pricelistline.Validate("Price Includes VAT", PriceListHeader."Price Includes VAT");
        Pricelistline.modify(true);
        Pricelistline.VALIDATE("Starting Date", startdate);
        Pricelistline.VALIDATE("Ending Date", enddata);
        Pricelistline.modify(true);
        pricelistline.VALIDATE("Currency Code", currcode);
        Pricelistline.modify(true);
        Pricelistline.validate("Unit Price", Unitprice);
        Pricelistline.modify(true);
        Pricelistline.Validate("Unit of Measure Code", UoM);
        Pricelistline.modify(true);
        Pricelistline.Validate("Minimum Quantity", minQty);
        Pricelistline.modify(true);

        Pricelistline.Verify();
        Pricelistline.get(Pricelistline."Price List Code", Pricelistline."Line No.");
        if Salessetup."Margin Approval" <> Salessetup."Margin Approval"::inActive then
            Pricelistline.Status := Pricelistline.Status::WaitingApproval;
        Pricelistline.modify(true);




    end;

    procedure RemoveCRLF(InputText: Text): Text
    var
        char13: char;
        char10: char;
    begin
        char13 := 13;
        char10 := 10;
        InputText := InputText.Replace(char13, '');
        InputText := InputText.Replace(char10, '');
        exit(InputText);
    end;

    procedure RemoveSpacesBetweenXmlTags(InputText: Text): Text
    var
        ResultText: Text;
        InTag: Boolean;
        i: Integer;
        CurrentChar: Char;
        SpaceBuffer: Text;
        LastWasClosing: Boolean;
    begin
        ResultText := '';
        SpaceBuffer := '';
        InTag := false;
        LastWasClosing := false;

        for i := 1 to StrLen(InputText) do begin
            CurrentChar := InputText[i];
            case true of
                CurrentChar = 60: // '<'
                    begin
                        SpaceBuffer := '';
                        InTag := true;
                        ResultText += Format(CurrentChar);
                    end;
                CurrentChar = 62: // '>'
                    begin
                        InTag := false;
                        LastWasClosing := true;
                        ResultText += Format(CurrentChar);
                    end;
                (CurrentChar = 32) and LastWasClosing and not InTag: // space after '>'
                    SpaceBuffer += Format(CurrentChar);
                else begin
                    if (SpaceBuffer <> '') and (CurrentChar <> 60) then
                        ResultText += SpaceBuffer;
                    SpaceBuffer := '';
                    LastWasClosing := false;
                    ResultText += Format(CurrentChar);
                end;
            end;
        end;
        exit(ResultText);
    end;


    procedure downloadtext2fil(filtext: text; filename: text)
    var
        TempBlob2: codeunit "Temp Blob";
        outStr: OutStream;

        inStr: InStream;
    begin
        TempBlob2.CreateOutStream(outStr, TextEncoding::UTF8);
        outStr.WriteText(filtext);
        TempBlob2.CreateInStream(inStr, TextEncoding::UTF8);

        File.DownloadFromStream(inStr, 'Export', '', '', fileName);
    end;
    // price list import <<

    procedure makeJsonPayloadShippingLabel(SalesHeader: Record "Sales Header"; NordiskPartyid: Code[10]): Text
    // CLOUD READY NEW
    var
        Amazsetup: Record "Amazon Setup";
        SalesLine: Record "Sales Line";
        Payload: JsonObject;
        shippingLabelRequestsArray: JsonArray;
        shippingLabelRequest: JsonObject;
        sellingParty: JsonObject;
        shipFromParty: JsonObject;
        sellingPartyId: JsonObject;
        shipFromPartyId: JsonObject;
        containersArray: JsonArray;
        container: JsonObject;
        packedItemsArray: JsonArray;
        packedItem: JsonObject;
        itemDetails: JsonObject;
        CompInfo: Record "Company Information";
        totextvar: Text;
        TempBlob: Codeunit "Temp Blob";
        outStr: OutStream;
        inStr: InStream;
        fileName: Text;
    begin
        Amazsetup.Get(NordiskPartyid);
        CompInfo.Get();

        // sellingParty
        sellingPartyId.Add('partyId', Amazsetup.ZyxelPartyid);
        sellingParty.Add('partyId', sellingPartyId);

        // shipFromParty (company address)
        shipFromPartyId.Add('partyId', NordiskPartyid);
        shipFromParty.Add('partyId', shipFromPartyId);

        // Build containers from sales lines
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.SetFilter("No.", '<>%1', '');
        if SalesLine.FindSet() then
            repeat
                Clear(packedItem);
                Clear(itemDetails);
                itemDetails.Add('productTitle', SalesLine.Description);
                itemDetails.Add('orderedQuantity', SalesLine.Quantity);
                packedItem.Add('itemSequenceNumber', SalesLine."Line No.");
                packedItem.Add('buyerProductIdentifier', SalesLine."No.");
                packedItem.Add('itemDetails', itemDetails);
                packedItemsArray.Add(packedItem);
            until SalesLine.Next() = 0;

        container.Add('containerType', 'carton');
        container.Add('containerSequenceNumber', 1);
        container.Add('packedItems', packedItemsArray);
        containersArray.Add(container);

        // Build the shipping label request object
        shippingLabelRequest.Add('purchaseOrderNumber', SalesHeader.AmazonePoNo);
        shippingLabelRequest.Add('sellingParty', sellingParty);
        shippingLabelRequest.Add('shipFromParty', shipFromParty);
        shippingLabelRequest.Add('labelFormat', 'PNG');
        shippingLabelRequest.Add('containers', containersArray);
        shippingLabelRequestsArray.Add(shippingLabelRequest);

        Payload.Add('shippingLabelRequests', shippingLabelRequestsArray);
        Payload.WriteTo(totextvar);

        if Amazsetup.testmode and GuiAllowed then begin
            TempBlob.CreateOutStream(outStr, TextEncoding::UTF8);
            Payload.WriteTo(outStr);
            TempBlob.CreateInStream(inStr, TextEncoding::UTF8);
            fileName := StrSubstNo('ShippingLabel_%1.txt', SalesHeader.AmazonePoNo);
            File.DownloadFromStream(inStr, 'Export', '', '', fileName);
        end;

        exit(totextvar);
    end;

    procedure SubmitShippingLabelRequest(SalesHeader: Record "Sales Header"): Boolean
    // CLOUD READY NEW
    var
        Amazsetup: Record "Amazon Setup";
        client: HttpClient;
        request: HttpRequestMessage;
        httpContent: HttpContent;
        contentHeaders: HttpHeaders;
        httpResponse: HttpResponseMessage;
        rdtToken: Text;
        jsonPayload: Text;
        responseText: Text;
        NordiskPartyid: Code[10];
        rdataElements: List of [Text];
        ShippingLabelsEndpoint: Text;
    begin
        NordiskPartyid := CopyStr(SalesHeader.AmazonSellpartyid, 1, 10);
        Amazsetup.Get(NordiskPartyid);

        if Amazsetup.URL_ShippingLabels = '' then
            Error('URL Shipping Labels is not configured in Amazon Setup for %1', NordiskPartyid);

        ShippingLabelsEndpoint := Amazsetup.URL_ShippingLabels;
        // "https://sellingpartnerapi-na.amazon.com/vendor/directFulfillment/shipping/v1/shippingLabels"

        // Get Restricted Data Token for this endpoint
        rdataElements.Add('shippingLabels');
        rdataElements.Add('sellingParty');
        rdataElements.Add('shipFromParty');
        rdataElements.Add('labelData');
        if not GetNewRestrictedDataToken(rdtToken, NordiskPartyid, 'POST', '/vendor/directFulfillment/shipping/v1/shippingLabels', rdataElements) then
            exit(false);

        jsonPayload := makeJsonPayloadShippingLabel(SalesHeader, NordiskPartyid);

        httpContent.WriteFrom(jsonPayload);
        httpContent.GetHeaders(contentHeaders);
        contentHeaders.Remove('Content-Type');
        contentHeaders.Add('Content-Type', 'application/json');

        request.Method := 'POST';
        request.SetRequestUri(ShippingLabelsEndpoint);
        //     request.GetHeaders().Add('x-amz-access-token', rdtToken);
        request.GetHeaders(contentHeaders);
        contentHeaders.Add('x-amz-access-token', rdtToken);
        contentHeaders.Add('Accept', 'application/json');
        request.Content := httpContent;

        if not client.Send(request, httpResponse) then begin
            Message('Shipping label request failed - could not connect to: %1', ShippingLabelsEndpoint);
            exit(false);
        end;

        if not httpResponse.IsSuccessStatusCode() then begin
            httpResponse.Content().ReadAs(responseText);
            if Amazsetup.testmode then
                Error('Shipping label error:\Status: %1\Reason: %2\Body: %3',
                      httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase(), responseText)
            else
                Message('Shipping label error:\Status: %1\Reason: %2',
                        httpResponse.HttpStatusCode(), httpResponse.ReasonPhrase());
            exit(false);
        end;

        httpResponse.Content().ReadAs(responseText);
        if Amazsetup.testmode and GuiAllowed then
            Message('Shipping label submitted OK:\%1', CopyStr(responseText, 1, 512));

        exit(true);
    end;





    procedure MARGINCHECK()
    var
        marginapproval: record "Margin Approval";
        marginapproval2: record "Margin Approval";
        salessetups: record "Sales & Receivables Setup";
    begin
        salessetups.get();
        if salessetups."Margin Approval" = salessetups."Margin Approval"::inActive then
            exit;


        marginapproval.setrange(requeststatus, marginapproval.requeststatus::new);
        if marginapproval.findset() then
            ProcessMarginApproval(marginapproval, true);
        //marginapproval2.get(marginapproval."Entry No.");
        //ProcessMarginApproval(marginapproval);
        //until marginapproval.next = 0;




    end;

    procedure PRICEAPPROVAL()
    var
        marginapproval: record "Margin Approval";
        marginapproval2: record "Margin Approval";
        salessetups: record "Sales & Receivables Setup";
        lastSource: code[20];
    begin
        salessetups.get();
        if salessetups."Margin Approval" = salessetups."Margin Approval"::inActive then
            exit;
        marginapproval.setrange("Source Type", marginapproval."Source Type"::"Price Book");
        marginapproval.setrange(Status, marginapproval.status::ReadyComment);
        marginapproval.setrange(requeststatus, marginapproval.requeststatus::WaitingPrice);
        marginapproval.setfilter("User Comment", '<>%1', '');
        if marginapproval.findset() then
            repeat
                if lastSource <> marginapproval."Customer No." then begin
                    marginapproval2.get(marginapproval."Entry No.");
                    lastSource := marginapproval."Customer No.";
                    ProcessPriceApproval(marginapproval2, true);
                end;
            until marginapproval.next = 0;
    end;


    procedure ORDERAPPROVAL()
    var
        marginapproval: record "Margin Approval";
        marginapproval2: record "Margin Approval";
        salessetups: record "Sales & Receivables Setup";
        lastSource: code[20];
    begin
        salessetups.get();
        if salessetups."Margin Approval" = salessetups."Margin Approval"::inActive then
            exit;

        marginapproval.SetCurrentKey("Source Type", "Sales Document Type", "Source No.");
        marginapproval.setrange("Source Type", marginapproval."Source Type"::Sales);
        marginapproval.setrange(requeststatus, marginapproval.requeststatus::WaitingPrice);
        marginapproval.setfilter("User Comment", '<>%1', '');
        if marginapproval.findset() then
            repeat
                if lastSource <> marginapproval."Source No." then begin
                    marginapproval2.get(marginapproval."Entry No.");
                    lastSource := marginapproval."Source No.";
                    ProcessOrderApproval(marginapproval2, true);
                end;
            until marginapproval.next = 0;
    end;

    procedure MarginapprovalRequiredSalesorder(SL: record "Sales Line"): Boolean
    var
        salessetups: record "Sales & Receivables Setup";
        SL2: Record "Sales Line";
        item: record item;
    begin

        if sl."Unit Price" = 0 then
            exit(false);
        salessetups.get();
        if salessetups."Margin Approval" <> salessetups."Margin Approval"::OrdersAndPricelist then
            exit(false);

        if sl.type <> sl.type::Item then
            exit(false);

        SL2.setrange("Document Type", sl."Document Type");
        sl2.setrange("Document No.", sl."Document No.");
        SL2.setrange(type, sl2.type::item);
        sl2.setrange("Overshipment Line No.", SL."Line No.");
        if not sl2.IsEmpty then
            exit(false);

        if not item.get(sl."No.") then
            exit(false);

        if item.type <> item.type::Inventory then
            exit(false);

        // Customer 
        if not MarginSOItemShouldApproves(SL) then
            exit(false);

        exit(true);
    end;

    procedure MarginapprovalSalesorder(var SL: record "Sales Line"): Boolean
    var
        marginApproval: record "Margin Approval";
    begin

        marginApproval.MarginApproved(
                        marginApproval."Source Type"::Sales,
                        SL."Document Type",
                        SL."Document No.",
                        SL."Line No.",
                        SL."Sell-to Customer No.",
                        SL."No.",
                        SL."Currency Code",
                        SL."Unit Price",
                        marginApproval.GetEntryNoSales(SL."Document No.", SL."Line No."), false);


        SL.MarginApprovalEntryNo := marginApproval.GetEntryNoSales(SL."Document No.", SL."Line No.");
        SL.MarginApprovalSOStatus := SL.MarginApprovalSOStatus::Waiting;  //

    end;


    procedure AllowReleaseMarginorder(SH: Record "Sales Header")
    var
        SL: Record "Sales Line";
        salessetups: record "Sales & Receivables Setup";
        Errorlabel: Label 'Margin approval is not done please await approval on %1';
        Confirmlabel: Label 'Margin approval is not done, do still want to release the order?';
        NotAllrejected: Boolean;
        UserSetup: Record "User Setup";
    begin


        begin
            salessetups.get();
            if UserSetup.get(UserId) then;
            if (salessetups."Margin Approval" = salessetups."Margin Approval"::OrdersAndPricelist) then begin
                SL.setrange("Document No.", sh."No.");
                SL.SetRange("Document Type", sh."Document Type");
                SL.setrange(Type, SL.type::Item);
                Sl.setfilter("No.", '<>%1', '');
                IF SL.findset then
                    repeat
                        IF not (SL.MarginApprovalSOStatus IN [SL.MarginApprovalSOStatus::Inactive, SL.MarginApprovalSOStatus::Approved]) then
                            IF not UserSetup."Allow Force Margin Approval" then
                                error(Errorlabel, sl."No.")
                            else if not Confirm(Confirmlabel, false) then
                                error(Errorlabel, sl."No.");
                    until SL.next = 0;

            end;
        end;
    end;

    // 09-10-2026 BK #558088
    [EventSubscriber(ObjectType::Table, Database::"Price List Line", 'OnBeforeDeleteEvent', '', false, false)]
    local procedure PriceListLineOnBeforeDelete(var Rec: Record "Price List Line"; RunTrigger: Boolean)
    begin
        // Only archive Sales Price Lists
        if Rec."Price Type" <> Rec."Price Type"::Sale then
            exit;

        ArchivePriceListLine(Rec);
    end;

    //09-10-2026 BK #558088
    procedure ArchivePriceListLine(PriceListLine: Record "Price List Line")
    var
        PriceListLineArchive: Record "Price List Line Archive";
    begin
        PriceListLineArchive.Init();
        PriceListLineArchive.TransferFields(PriceListLine, false);

        PriceListLineArchive."Entry No." := 0;
        PriceListLineArchive."Line No." := PriceListLine."Line No.";

        PriceListLineArchive.Insert();
    end;
    //09-10-2026 BK #558088
    procedure RestorePriceListLines(PriceListCode: Code[20])
    var
        PriceListLine: Record "Price List Line";
        PriceListLineArchive: Record "Price List Line Archive";
    begin
        PriceListLineArchive.SetRange("Price List Code", PriceListCode);

        if PriceListLineArchive.FindSet() then
            repeat
                if not PriceListLine.Get(
                    PriceListCode,
                    PriceListLineArchive."Line No.")
                then begin

                    PriceListLine.Init();
                    PriceListLine.TransferFields(PriceListLineArchive, false);

                    // Set primary key explicitly
                    PriceListLine."Price List Code" := PriceListLineArchive."Price List Code";
                    PriceListLine."Line No." := PriceListLineArchive."Line No.";
                    PriceListLine.status := PriceListLine.Status::Draft;

                    PriceListLine.Insert(true);
                end;

            until PriceListLineArchive.Next() = 0;
    end;

    //09-10-2026 BK #558088
    procedure DeleteArchive(PriceListCode: Code[20])
    var
        PriceListLineArchive: Record "Price List Line Archive";
    begin
        PriceListLineArchive.SetRange("Price List Code", PriceListCode);
        PriceListLineArchive.DeleteAll();
    end;

    procedure MarkPriceListForSend(PriceListCode: Code[20])
    var
        MarginApproval: Record "Margin Approval";
    begin
        MarginApproval.SetRange("Source Type", MarginApproval."Source Type"::"Price Book");
        MarginApproval.SetRange("Source No.", PriceListCode);
        MarginApproval.SetRange(Status, MarginApproval.Status::Waiting);
        if MarginApproval.FindSet(true) then
            repeat
                MarginApproval.Validate(Status, MarginApproval.Status::New);
                MarginApproval.Modify(true);
            until MarginApproval.Next() = 0;
    end;

    procedure MarkSalesOrderForSend(SalesOrderNo: Code[20])
    var
        MarginApproval: Record "Margin Approval";
    begin
        MarginApproval.SetRange("Source Type", MarginApproval."Source Type"::Sales);
        MarginApproval.SetRange("Source No.", SalesOrderNo);
        MarginApproval.SetRange(Status, MarginApproval.Status::Waiting);
        if MarginApproval.FindSet(true) then
            repeat
                MarginApproval.Validate(Status, MarginApproval.Status::New);
                MarginApproval.Modify(true);
            until MarginApproval.Next() = 0;
    end;

    procedure MarkAllCommentReady()
    var
        MarginApproval: Record "Margin Approval";
        MarginApprovalMod: Record "Margin Approval";
    begin
        MarginApproval.SetRange(Status, MarginApproval.Status::WaitingComment);
        MarginApproval.setfilter("User Comment", '<>%1', '');
        if MarginApproval.FindSet(true) then
            repeat
                MarginApprovalMod.get(MarginApproval."Entry No.");
                MarginApprovalmod.Validate(Status, MarginApproval.Status::ReadyComment);
                MarginApprovalmod.Modify(true);
            until MarginApproval.Next() = 0;
    end;

    Procedure reRunIsApprovedreplyHQ(var Marginapproval: Record "Margin Approval")
    var
    begin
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
        Marginapproval.Modify(false);
        Case Marginapproval.Status OF
            Marginapproval.Status::Approved:
                Marginapproval.Setapprovedpricebookline(MarginApproval);
            Marginapproval.Status::Rejected:
                Marginapproval.SetRejectedpricebookline(MarginApproval);
        end;


    end;

    // Margin API setup: the TST code in test, the PRD code in production.
    local procedure GetMarginSetup(var Marginsetup: Record "Amazon Setup"; TestCode: Code[10]; ProductionCode: Code[10])
    var
        ServEnviron: Record "Server Environment";
        SetupCode: Code[10];
        lText001: Label 'Please create %1 in setup';
    begin
        if ServEnviron.ProductionEnvironment() then
            SetupCode := ProductionCode
        else
            SetupCode := TestCode;
        if not Marginsetup.Get(SetupCode) then
            Error(lText001, SetupCode);
    end;

    // Margin approval mails >>
    // Job queue parameter 'MAILCOMMENT': lines waiting for a user comment.
    // Flow 1: one mail to each user with the user's own lines. Flow 2: one mail to the mail code's recipients with all lines.
    procedure mailCommentWaiting()
    var
        MarginApproval: Record "Margin Approval";
        MailCode: Code[10];
        lText001: Label 'The following margin approval lines are waiting for your comment:';
        lText002: Label 'The following margin approval lines are waiting for a user comment:';
    begin
        MailCode := GetMarginMailCode(false);
        if MailCode = '' then
            exit;

        MarginApproval.SetRange(Status, MarginApproval.Status::WaitingComment);
        SendMarginApprovalMails(MarginApproval, MailCode, lText001, lText002, false);
    end;

    // Job queue parameter 'MAILREJECTED': rejected lines not mailed before. Same two flows; each line is mailed once.
    procedure MailRejectedLine()
    var
        MarginApproval: Record "Margin Approval";
        MailCode: Code[10];
        lText001: Label 'The following margin approval lines have been rejected:';
    begin
        MailCode := GetMarginMailCode(true);
        if MailCode = '' then
            exit;

        MarginApproval.SetRange(Status, MarginApproval.Status::Rejected);
        MarginApproval.SetRange("Rejected Mail Sent", false);
        SendMarginApprovalMails(MarginApproval, MailCode, lText001, lText001, true);
    end;

    local procedure GetMarginMailCode(Rejected: Boolean): Code[10]
    var
        MarginSetup: Record "Amazon Setup";
    begin
        MarginSetup.SetRange(Apitype, ZyxelApitype::Margin);
        if Rejected then begin
            MarginSetup.SetFilter("Rejected Mail Code", '<>%1', '');
            if MarginSetup.FindFirst() then
                exit(MarginSetup."Rejected Mail Code");
        end else begin
            MarginSetup.SetFilter("User Approval Mail Code", '<>%1', '');
            if MarginSetup.FindFirst() then
                exit(MarginSetup."User Approval Mail Code");
        end;
    end;

    local procedure SendMarginApprovalMails(var MarginApproval: Record "Margin Approval"; MailCode: Code[10]; UserHeader: Text; MailCodeHeader: Text; Rejected: Boolean)
    var
        EmailAddress: Record "E-mail address";
        UserSetup: Record "User Setup";
        MarginApprovalMod: Record "Margin Approval";
        EmailAddMgt: Codeunit "E-mail Address Management";
        UserNames: List of [Code[50]];
        UserName: Code[50];
        MailedEntryNos: List of [Integer];
        EntryNo: Integer;
        Body: Text;
    begin
        if not EmailAddress.Get(MailCode) then
            exit;

        // Flow 1: the users. Only the user's own e-mail, not the mail code's recipients.
        CollectMarginUsers(MarginApproval, UserNames);
        foreach UserName in UserNames do
            if (UserName <> '') and UserSetup.Get(UserName) and (UserSetup."E-Mail" <> '') then begin
                MarginApproval.SetRange("User Name", UserName);
                if MarginApproval.FindSet() then begin
                    Body := BuildMarginApprovalMailBody(MarginApproval, UserHeader, Rejected, false, MailedEntryNos);
                    EmailAddMgt.CreateEmailWithBodytextToRecipient(MailCode, UserSetup."E-Mail", Body, '');
                    EmailAddMgt.Send();
                end;
            end;
        MarginApproval.SetRange("User Name");

        // Flow 2: the mail code's recipients. One mail with all lines.
        if EmailAddress.Recipients <> '' then
            if MarginApproval.FindSet() then begin
                Body := BuildMarginApprovalMailBody(MarginApproval, MailCodeHeader, Rejected, true, MailedEntryNos);
                EmailAddMgt.CreateEmailWithBodytext2(MailCode, '', Body, '');
                EmailAddMgt.Send();
            end;

        if Rejected then begin
            foreach EntryNo in MailedEntryNos do
                if MarginApprovalMod.Get(EntryNo) then begin
                    MarginApprovalMod."Rejected Mail Sent" := true;
                    MarginApprovalMod."Rejected Mail Sent Date" := CurrentDateTime();
                    MarginApprovalMod.Modify(false);
                end;
            Commit();
        end;
    end;

    local procedure CollectMarginUsers(var MarginApproval: Record "Margin Approval"; var UserNames: List of [Code[50]])
    begin
        Clear(UserNames);
        if MarginApproval.FindSet() then
            repeat
                if not UserNames.Contains(MarginApproval."User Name") then
                    UserNames.Add(MarginApproval."User Name");
            until MarginApproval.Next() = 0;
    end;

    local procedure BuildMarginApprovalMailBody(var MarginApproval: Record "Margin Approval"; Header: Text; Rejected: Boolean; ShowUser: Boolean; var MailedEntryNos: List of [Integer]): Text
    var
        Body: TextBuilder;
        lText001: Label 'Link';
        lText002: Label 'Open';
    begin
        Body.Append('<p>' + HtmlText(Header) + '</p>');
        Body.Append('<table border="1" cellspacing="0" cellpadding="3" style="border-collapse:collapse">');
        Body.Append('<tr>');
        AddHtmlCell(Body, MarginApproval.FieldCaption("Entry No."), true);
        if ShowUser then
            AddHtmlCell(Body, MarginApproval.FieldCaption("User Name"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Source Type"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Sales Document Type"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Source No."), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Source Line No."), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Customer No."), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Customer Name"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Item No."), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Unit Price"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Currency Code"), true);
        AddHtmlCell(Body, MarginApproval.FieldCaption("Status Date"), true);
        if Rejected then
            AddHtmlCell(Body, MarginApproval.FieldCaption("Approver Comment"), true);
        if not ShowUser then
            AddHtmlCell(Body, lText001, true);
        Body.Append('</tr>');
        repeat
            Body.Append('<tr>');
            AddHtmlCell(Body, Format(MarginApproval."Entry No."), false);
            if ShowUser then
                AddHtmlCell(Body, MarginApproval."User Name", false);
            AddHtmlCell(Body, Format(MarginApproval."Source Type"), false);
            AddHtmlCell(Body, Format(MarginApproval."Sales Document Type"), false);
            AddHtmlCell(Body, MarginApproval."Source No.", false);
            AddHtmlCell(Body, Format(MarginApproval."Source Line No."), false);
            AddHtmlCell(Body, MarginApproval."Customer No.", false);
            AddHtmlCell(Body, GetMarginCustomerName(MarginApproval."Customer No."), false);
            AddHtmlCell(Body, MarginApproval."Item No.", false);
            AddHtmlCell(Body, Format(MarginApproval."Unit Price", 0, '<Precision,2:5><Standard Format,0>'), false);
            AddHtmlCell(Body, MarginApproval."Currency Code", false);
            AddHtmlCell(Body, Format(MarginApproval."Status Date"), false);
            if Rejected then
                AddHtmlCell(Body, MarginApproval."Approver Comment", false);
            if not ShowUser then  // Only in the mail to the user.
                Body.Append('<td><a href="' + HtmlText(GetMarginApprovalUrl(MarginApproval."Entry No.")) + '">' + HtmlText(lText002) + '</a></td>');
            Body.Append('</tr>');
            if not MailedEntryNos.Contains(MarginApproval."Entry No.") then
                MailedEntryNos.Add(MarginApproval."Entry No.");
        until MarginApproval.Next() = 0;
        Body.Append('</table></br>');
        exit(Body.ToText());
    end;

    local procedure GetMarginCustomerName(CustomerNo: Code[20]): Text
    var
        Customer: Record Customer;
    begin
        if CustomerNo = '' then
            exit('');
        Customer.SetLoadFields(Name);
        if Customer.Get(CustomerNo) then
            exit(Customer.Name);
    end;

    // Web client link to the "Margin Approvals" page, filtered to the one entry.
    local procedure GetMarginApprovalUrl(EntryNo: Integer): Text
    var
        MarginApproval: Record "Margin Approval";
    begin
        MarginApproval.SetRange("Entry No.", EntryNo);
        if not MarginApproval.FindFirst() then
            exit('');
        exit(GetUrl(ClientType::Web, CompanyName(), ObjectType::Page, Page::"Margin Approvals", MarginApproval, true));
    end;

    local procedure AddHtmlCell(var Body: TextBuilder; Value: Text; IsHeader: Boolean)
    begin
        if IsHeader then
            Body.Append('<th align="left">' + HtmlText(Value) + '</th>')
        else
            Body.Append('<td>' + HtmlText(Value) + '</td>');
    end;

    local procedure HtmlText(Value: Text): Text
    begin
        // Escape HTML, and keep "%" and "LINK" out of the text, because the mail codeunit treats them as merge field markers.
        Value := Value.Replace('&', '&amp;');
        Value := Value.Replace('<', '&lt;');
        Value := Value.Replace('>', '&gt;');
        Value := Value.Replace('"', '&quot;');
        Value := Value.Replace('%', '&#37;');
        Value := Value.Replace('LINK', 'L&#73;NK');
        exit(Value);
    end;
    // Margin approval mails <<

    var
        ZyxelApitype: enum zyxelApitype;

}
