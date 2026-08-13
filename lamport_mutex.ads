-- lamport_mutex.ads
-- Package specification for Lamport's Distributed Mutual Exclusion Algorithm.

package Lamport_Mutex is

   -- Constants for the simulation
   Max_Nodes : constant := 10;
   
   -- Custom types for strong typing
   type Node_Id is range 1 .. Max_Nodes;
   type Timestamp is new Natural;

   -- Messages in the distributed system
   type Message_Type is (Msg_Request, Msg_Reply, Msg_Release);
   
   -- Supported variants of the algorithm
   type Algorithm_Variant is (Lamport_Original, Ricart_Agrawala);

   -- Record representing a network message
   type Message is record
      Msg_Type : Message_Type;
      Sender   : Node_Id;
      Time     : Timestamp;
   end record;

   -- Array for buffering outgoing messages
   type Message_Array is array (Positive range <>) of Message;

   -- Wrapper to handle an arbitrary number of outgoing messages safely
   type Outgoing_Messages is record
      Count : Natural := 0;
      Msgs  : Message_Array (1 .. Max_Nodes);
   end record;

   -- Primary state record for a node (Hidden details in private section)
   type Node_State is private;

   -- Exceptions
   Queue_Overflow_Error   : exception;
   Element_Not_Found_Error : exception;

   -- Primary Operations --

   -- Initialize a node with its ID and the chosen algorithm variant
   procedure Initialize (State   : out Node_State; 
                         Id      : Node_Id; 
                         Variant : Algorithm_Variant);

   -- Node initiates a request to enter the Critical Section (CS)
   procedure Request_CS (State    : in out Node_State; 
                         Outgoing : out Outgoing_Messages);

   -- Node processes an incoming message and potentially generates outgoing responses
   procedure Process_Message (State    : in out Node_State; 
                              Msg      : in Message; 
                              Outgoing : out Outgoing_Messages);

   -- Node releases the Critical Section, allowing others to enter
   procedure Release_CS (State    : in out Node_State; 
                         Outgoing : out Outgoing_Messages);

   -- Checks if the node has met the criteria to enter the CS
   function Can_Enter_CS (State : Node_State) return Boolean;
   
   -- Helper to expose internal clock for testing
   function Get_Clock (State : Node_State) return Timestamp;

private
   type Request_Record is record
      Sender : Node_Id;
      Time   : Timestamp;
   end record;

   type Request_Array is array (1 .. Max_Nodes) of Request_Record;

   -- Named array types for Replies and Deferred
   type Reply_Array is array (Node_Id) of Boolean;
   type Deferred_Array is array (Node_Id) of Boolean;

   type Node_State is record
      Id              : Node_Id;
      Variant         : Algorithm_Variant;
      Clock           : Timestamp := 0;
      
      -- Priority queue for Lamport's original (ordered by Time, then ID)
      Queue           : Request_Array;
      Queue_Size      : Natural := 0;
      
      -- Track replies received for the current request
      Replies         : Reply_Array := (others => False);
      
      -- Track deferred replies (Ricart-Agrawala specific)
      Deferred        : Deferred_Array := (others => False);
      
      -- Status flags
      Is_Requesting   : Boolean := False;
      Request_Time    : Timestamp := 0;
   end record;

end Lamport_Mutex;
