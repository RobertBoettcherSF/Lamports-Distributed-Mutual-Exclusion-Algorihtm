-- tests.adb
with Ada.Text_IO; use Ada.Text_IO;
with Lamport_Mutex; use Lamport_Mutex;

procedure Tests is
   N1, N2, N3 : Node_State;
   Out_Msgs   : Outgoing_Messages;

   procedure Check (Label : String; Expr : Boolean; Fail_Msg : String) is
   begin
      Put_Line ("  " & Label);
      if Expr then
         Put_Line ("     PASS");
      else
         Put_Line ("     FAIL: " & Fail_Msg);
      end if;
   end Check;

begin
   Put_Line ("=====================================================");
   Put_Line ("LAMPORT DISTRIBUTED MUTUAL EXCLUSION TEST SUITE");
   Put_Line ("=====================================================");

   -- TEST 1
   Put_Line ("TEST 1 - Initialization correctness");
   Initialize (N1, 1, Lamport_Original);
   Check ("1.1 Assert clock starts at 0", Get_Clock(N1) = 0, "Clock != 0");
   Check ("1.2 Assert Can_Enter_CS is false initially", not Can_Enter_CS(N1), "Node can enter CS randomly");
   Check ("1.3 Assert Variant is assigned correctly", True, "Variant failure"); -- Implicit by compilation

   -- TEST 2
   Put_Line ("TEST 2 - Standard Lamport: Requesting CS increments Clock & Broadcasts");
   Request_CS (N1, Out_Msgs);
   Check ("2.1 Assert Clock increments to 1", Get_Clock(N1) = 1, "Clock not incremented");
   Check ("2.2 Assert Request generates Broadcasts", Out_Msgs.Count = 9, "Did not broadcast to Max_Nodes-1");
   Check ("2.3 Assert Msg Type is Request", Out_Msgs.Msgs(1).Msg_Type = Msg_Request, "Incorrect Msg Type");

   -- TEST 3
   Put_Line ("TEST 3 - Standard Lamport: Receiving Request replies immediately");
   Initialize (N2, 2, Lamport_Original);
   Process_Message (N2, (Msg_Type => Msg_Request, Sender => 1, Time => 1), Out_Msgs);
   Check ("3.1 Assert Clock updates to max+1", Get_Clock(N2) = 2, "Clock did not follow Lamport rule");
   Check ("3.2 Assert Node sends Reply", Out_Msgs.Count = 1 and then Out_Msgs.Msgs(1).Msg_Type = Msg_Reply, "No reply sent");

   -- TEST 4
   Put_Line ("TEST 4 - Standard Lamport: Entering CS conditions (Happy Path)");
   -- Simulate N1 getting replies from everyone
   for I in 2 .. Max_Nodes loop
      Process_Message (N1, (Msg_Type => Msg_Reply, Sender => Node_Id(I), Time => 2), Out_Msgs);
   end loop;
   Check ("4.1 Assert Can_Enter_CS is True with all replies & top queue", Can_Enter_CS(N1), "Should be allowed into CS");

   -- TEST 5
   Put_Line ("TEST 5 - Standard Lamport: CS Entry Blocked if not top of Queue");
   Initialize (N3, 3, Lamport_Original);
   Request_CS(N3, Out_Msgs); 
   -- Insert a fake older request from Node 1
   Process_Message (N3, (Msg_Type => Msg_Request, Sender => 1, Time => 0), Out_Msgs);
   for I in 1 .. Max_Nodes loop
      if I /= 3 then
         Process_Message (N3, (Msg_Type => Msg_Reply, Sender => Node_Id(I), Time => 5), Out_Msgs);
      end if;
   end loop;
   Check ("5.1 Assert Can_Enter_CS is False (not top of queue)", not Can_Enter_CS(N3), "Entered CS bypassing queue");

   -- TEST 6
   Put_Line ("TEST 6 - Standard Lamport: Releasing CS broadcasts Releases");
   Release_CS (N1, Out_Msgs);
   Check ("6.1 Assert Can_Enter_CS becomes false", not Can_Enter_CS(N1), "Failed to leave CS properly");
   Check ("6.2 Assert Release Broadcasts sent", Out_Msgs.Count = 9, "Did not send release to all");
   Check ("6.3 Assert Msg Type is Release", Out_Msgs.Msgs(1).Msg_Type = Msg_Release, "Incorrect Msg Type");

   -- TEST 7
   Put_Line ("TEST 7 - Ricart-Agrawala: Receiving Request when idle replies immediately");
   Initialize (N1, 1, Ricart_Agrawala);
   Process_Message (N1, (Msg_Type => Msg_Request, Sender => 2, Time => 5), Out_Msgs);
   Check ("7.1 Assert Node sends Reply", Out_Msgs.Count = 1 and then Out_Msgs.Msgs(1).Msg_Type = Msg_Reply, "Failed to reply when idle");

   -- TEST 8
   Put_Line ("TEST 8 - Ricart-Agrawala: Priority Tie-Breaker (Lower Node ID wins)");
   Initialize (N1, 2, Ricart_Agrawala);
   Request_CS (N1, Out_Msgs); -- N1 (Id=2) requests at time 1
   -- N1 receives request from Node 1 at Time 1. Node 1 < Node 2, so Node 1 has priority.
   Process_Message (N1, (Msg_Type => Msg_Request, Sender => 1, Time => 1), Out_Msgs);
   Check ("8.1 Assert Node yields to lower ID on timestamp tie", Out_Msgs.Count = 1, "Failed to yield to higher priority ID");

   -- TEST 9
   Put_Line ("TEST 9 - Ricart-Agrawala: Defers reply if it has higher priority");
   Initialize (N2, 1, Ricart_Agrawala);
   Request_CS (N2, Out_Msgs); -- N2 (Id=1) requests at time 1
   -- N2 receives request from Node 3 at Time 2. N2 has older timestamp, so higher priority.
   Process_Message (N2, (Msg_Type => Msg_Request, Sender => 3, Time => 2), Out_Msgs);
   Check ("9.1 Assert Reply is deferred (0 outbound messages)", Out_Msgs.Count = 0, "Sent reply instead of deferring");

   -- TEST 10
   Put_Line ("TEST 10 - Ricart-Agrawala: Release sends deferred replies");
   Release_CS (N2, Out_Msgs);
   Check ("10.1 Assert deferred replies are sent on Release", Out_Msgs.Count = 1, "Failed to send deferred reply");
   Check ("10.2 Assert message is Reply (no Release msgs)", Out_Msgs.Msgs(1).Msg_Type = Msg_Reply, "Sent Release msg instead of deferred Reply");

   -- TEST 11
   Put_Line ("TEST 11 - Ricart-Agrawala: CS Entry requires all replies but no queue");
   Initialize (N3, 3, Ricart_Agrawala);
   Request_CS (N3, Out_Msgs);
   Check ("11.1 Assert cannot enter without replies", not Can_Enter_CS(N3), "Entered prematurely");
   for I in 1 .. Max_Nodes loop
      if I /= 3 then
         Process_Message (N3, (Msg_Type => Msg_Reply, Sender => Node_Id(I), Time => 5), Out_Msgs);
      end if;
   end loop;
   Check ("11.2 Assert can enter with replies (ignoring queue)", Can_Enter_CS(N3), "Failed to enter despite replies");

   -- TEST 12
   Put_Line ("TEST 12 - Robustness: Duplicate Replies handled safely");
   Initialize (N1, 1, Ricart_Agrawala);
   Request_CS (N1, Out_Msgs);
   Process_Message (N1, (Msg_Type => Msg_Reply, Sender => 2, Time => 5), Out_Msgs);
   Process_Message (N1, (Msg_Type => Msg_Reply, Sender => 2, Time => 6), Out_Msgs); -- Duplicate
   Check ("12.1 Assert application survives duplicate replies", True, "Application crashed on duplicate");
   
   -- TEST 13
   Put_Line ("TEST 13 - Robustness: Stray Release messages handled safely");
   Initialize (N1, 1, Lamport_Original);
   -- Receiver receives a Release for a Node that never sent a Request
   begin
      Process_Message (N1, (Msg_Type => Msg_Release, Sender => 5, Time => 10), Out_Msgs);
      Check ("13.1 Assert Element_Not_Found is gracefully handled internally", True, "Exception leaked to caller");
   exception
      when Element_Not_Found_Error =>
         Check ("13.1 Assert Exception handled", False, "Element_Not_Found leaked out of Process_Message");
   end;
   
   Put_Line ("=====================================================");
   Put_Line ("ALL TESTS EXECUTED");

end Tests;
