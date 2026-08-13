-- lamport_mutex.adb
-- Package body implementing standard Lamport Mutex & Ricart-Agrawala variants.

package body Lamport_Mutex is

   -----------------------
   -- Helper Functions --
   -----------------------

   -- Compares two requests. Lower timestamp wins. If equal, lower Node_Id wins.
   function Has_Higher_Priority (A, B : Request_Record) return Boolean is
   begin
      if A.Time < B.Time then
         return True;
      elsif A.Time > B.Time then
         return False;
      else
         return A.Sender < B.Sender;
      end if;
   end Has_Higher_Priority;

   -- Inserts a request into the priority queue (Standard Lamport)
   procedure Insert_Queue (State : in out Node_State; Req : Request_Record) is
      Insert_Pos : Positive := 1;
   begin
      if State.Queue_Size >= Max_Nodes then
         raise Queue_Overflow_Error;
      end if;

      -- Find insertion point
      while Insert_Pos <= State.Queue_Size and then 
            Has_Higher_Priority(State.Queue(Insert_Pos), Req) 
      loop
         Insert_Pos := Insert_Pos + 1;
      end loop;

      -- Shift elements right
      for I in reverse Insert_Pos .. State.Queue_Size loop
         State.Queue(I + 1) := State.Queue(I);
      end loop;

      State.Queue(Insert_Pos) := Req;
      State.Queue_Size := State.Queue_Size + 1;
   end Insert_Queue;

   -- Removes a request from the queue (Standard Lamport)
   procedure Remove_Queue (State : in out Node_State; Sender : Node_Id) is
      Found_Pos : Natural := 0;
   begin
      for I in 1 .. State.Queue_Size loop
         if State.Queue(I).Sender = Sender then
            Found_Pos := I;
            exit;
         end if;
      end loop;

      if Found_Pos = 0 then
         raise Element_Not_Found_Error;
      end if;

      -- Shift elements left
      for I in Found_Pos .. State.Queue_Size - 1 loop
         State.Queue(I) := State.Queue(I + 1);
      end loop;
      State.Queue_Size := State.Queue_Size - 1;
   end Remove_Queue;

   -----------------------
   -- Public Subprograms--
   -----------------------

   procedure Initialize (State   : out Node_State; 
                         Id      : Node_Id; 
                         Variant : Algorithm_Variant) is
   begin
      State.Id := Id;
      State.Variant := Variant;
      State.Clock := 0;
      State.Queue_Size := 0;
      State.Is_Requesting := False;
      State.Replies := (others => False);
      State.Deferred := (others => False);
   end Initialize;

   function Get_Clock (State : Node_State) return Timestamp is
   begin
      return State.Clock;
   end Get_Clock;

   procedure Request_CS (State : in out Node_State; Outgoing : out Outgoing_Messages) is
   begin
      State.Clock := State.Clock + 1;
      State.Is_Requesting := True;
      State.Request_Time := State.Clock;
      State.Replies := (others => False);
      State.Replies(State.Id) := True; -- Implicitly reply to self
      Outgoing.Count := 0;

      if State.Variant = Lamport_Original then
         Insert_Queue(State, (Sender => State.Id, Time => State.Clock));
      end if;

      -- Broadcast request to all other nodes
      for I in Node_Id'Range loop
         if I /= State.Id then
            Outgoing.Count := Outgoing.Count + 1;
            Outgoing.Msgs(Outgoing.Count) := 
              (Msg_Type => Msg_Request, Sender => State.Id, Time => State.Clock);
         end if;
      end loop;
   end Request_CS;

   procedure Process_Message (State    : in out Node_State; 
                              Msg      : in Message; 
                              Outgoing : out Outgoing_Messages) is
      Reply_Msg : Message;
      We_Have_Priority : Boolean;
   begin
      Outgoing.Count := 0;
      
      -- Update logical clock (Lamport Clock rule)
      State.Clock := Timestamp'Max(State.Clock, Msg.Time) + 1;

      case Msg.Msg_Type is
         when Msg_Request =>
            if State.Variant = Lamport_Original then
               Insert_Queue(State, (Sender => Msg.Sender, Time => Msg.Time));
               -- Lamport original always replies immediately to a request
               Outgoing.Count := 1;
               Outgoing.Msgs(1) := (Msg_Type => Msg_Reply, Sender => State.Id, Time => State.Clock);
            else
               -- Ricart-Agrawala Variant Logic
               We_Have_Priority := State.Is_Requesting and then
                 Has_Higher_Priority((Sender => State.Id, Time => State.Request_Time),
                                     (Sender => Msg.Sender, Time => Msg.Time));

               if We_Have_Priority then
                  -- Defer the reply until we exit the CS
                  State.Deferred(Msg.Sender) := True;
               else
                  -- Reply immediately
                  Outgoing.Count := 1;
                  Outgoing.Msgs(1) := (Msg_Type => Msg_Reply, Sender => State.Id, Time => State.Clock);
               end if;
            end if;

         when Msg_Reply =>
            State.Replies(Msg.Sender) := True;

         when Msg_Release =>
            if State.Variant = Lamport_Original then
               begin
                  Remove_Queue(State, Msg.Sender);
               exception
                  when Element_Not_Found_Error => null; -- Robustness for malformed releases
               end;
            end if;
            -- Ricart-Agrawala does not use Release messages, they are ignored.
      end case;
   end Process_Message;

   procedure Release_CS (State : in out Node_State; Outgoing : out Outgoing_Messages) is
   begin
      Outgoing.Count := 0;
      State.Is_Requesting := False;
      State.Clock := State.Clock + 1;

      if State.Variant = Lamport_Original then
         Remove_Queue(State, State.Id);
         -- Broadcast release to all other nodes
         for I in Node_Id'Range loop
            if I /= State.Id then
               Outgoing.Count := Outgoing.Count + 1;
               Outgoing.Msgs(Outgoing.Count) := 
                 (Msg_Type => Msg_Release, Sender => State.Id, Time => State.Clock);
            end if;
         end loop;
      else
         -- Ricart-Agrawala: Send deferred replies instead of release messages
         for I in Node_Id'Range loop
            if State.Deferred(I) then
               State.Deferred(I) := False;
               Outgoing.Count := Outgoing.Count + 1;
               Outgoing.Msgs(Outgoing.Count) := 
                 (Msg_Type => Msg_Reply, Sender => State.Id, Time => State.Clock);
            end if;
         end loop;
      end if;
   end Release_CS;

   function Can_Enter_CS (State : Node_State) return Boolean is
      All_Replied : Boolean := True;
   begin
      -- Must have received replies from ALL nodes
      for I in Node_Id'Range loop
         if not State.Replies(I) then
            All_Replied := False;
            exit;
         end if;
      end loop;

      if not All_Replied then
         return False;
      end if;

      if State.Variant = Lamport_Original then
         -- Must be at the top of the priority queue
         return State.Queue_Size > 0 and then State.Queue(1).Sender = State.Id;
      else
         -- Ricart-Agrawala: Gaining all replies is sufficient
         return True;
      end if;
   end Can_Enter_CS;

end Lamport_Mutex;
