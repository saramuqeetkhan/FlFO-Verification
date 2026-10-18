module fifo (
input wr, rd, clk, rst, 
input [7:0] din, output reg [7:0] dout, 
output full, empty);
  
  logic [3:0] wptr=0;
  logic [3:0] rptr=0;
  logic [7:0] fifo [15:0];
  int count=0;
  int clkcyc=0;     
  
  always @(posedge clk) begin
    if (rst==1)begin
     wptr<=0;
     rptr<=0;
     count<=0;
    end
         
    else if(wr && !full) begin
      fifo[wptr]<= din;
      wptr<= wptr+1;
      count= count+1;
      end

         
    else if (rd && !empty) begin
      dout <= fifo[rptr];
      rptr <= rptr+1;
      count = count-1;
    end
  end

  assign empty = (count==0)? 1:0;
  assign full = (count==16)? 1:0;

endmodule
  
  interface fifo_inf;
    logic [7:0] din;
    logic [7:0] dout;
    logic wr, rd;
    logic clk, rst;
    logic full, empty;
  endinterface
  
  class transaction;
  rand bit [7:0] din=0;
  bit [7:0] dout=0;
  rand bit wr, rd;
  bit full, empty;
  
  constraint write {
    wr + rd == 1;
  }

   constraint read {
     (rd==1)-> (din==0);
   }
   endclass

class generator;
  transaction t;
  mailbox #(transaction) mbx;
  event next;
  event done;
  int count=0;
  int i=0;
  
  function new(mailbox #(transaction) mbx);
    this.mbx=mbx;
    t= new();
  endfunction
  
  task run();
    repeat (count)
      begin
        assert(t.randomize()) 
        else 
        $display("Randomization failed");
        mbx.put(t);
        i++;
         $display("--------------------------------------"); 
        $display("[GEN] : iteration : %0d, rd:%0d, wr:%0d, Din: %0d", i, t.rd, t.wr, t.din);
        @(next);
      end
        -> done;
   endtask                
   endclass
               
               
 class driver;
   transaction t1;
   virtual fifo_inf inf;
   mailbox #(transaction) mbx;
   
   function new (mailbox #(transaction) mbx);
     this.mbx= mbx;
   endfunction
   
   task reset();
     inf.rst<=1;
     inf.rd<=0;
     inf.wr<=0;
     inf.din<=0;
     repeat(5) @(posedge inf.clk);
     inf.rst<=0;
     $display("[DRV] : DUT Reset Done");
    $display("------------------------------------------");
   endtask
   
   task read();
     @(posedge inf.clk);
     inf.rd <=t1.rd;
     inf.wr <=t1.wr;
     inf.din <= t1.din;
     @(posedge inf.clk);
     $display("[DVR] Reading data");
     inf.rd<=0;
   endtask
   
   task write();
     @(posedge inf.clk);
     inf.wr <=t1.wr;
     inf.rd <=t1.rd;
     inf.din <= t1.din;
     @(posedge inf.clk);
     $display("[DVR] Writing Data: %0d", inf.din);
     inf.wr<=0;
   endtask
       
   task run();
     forever begin
     mbx.get(t1);
       if(t1.wr ==1)
         write();
       else
         read();
       $display("DATA SENT TO DUT: rd:%0d, wr:%0d, Din: %0d", t1.rd, t1.wr, t1.din);
     end
   endtask
 endclass
               
               
 class monitor;
   virtual fifo_inf inf;
   transaction t2;
   mailbox #(transaction) mbx;
   
   function new(mailbox #(transaction) mbx);
     this.mbx= mbx;
   endfunction
   
   task run();

    forever begin
      t2= new();
      repeat(2) @(posedge inf.clk);
      t2.din = inf.din;
      t2.full = inf.full;
      t2.empty = inf.empty;
      t2.rd = inf.rd;
      t2.wr = inf.wr;
      @(posedge inf.clk);
      t2.dout = inf.dout;
      inf.dout=0;
      mbx.put(t2);
      $display("[MON]: DATA RECEIVED FROM DUT: Din: %0d, Dout:%0d, rd:%0d, wr:%0d, full:%0d, empty:%0d", t2.din, t2.dout, t2.rd, t2.wr, t2.full, t2.empty);
    end
   endtask
 endclass
               
class scoreboard;
  mailbox #(transaction) mbx;
  transaction t3;
  bit [7:0] data[$];
  bit [7:0] temp;
  int err=0;
  event next;
  
  function new(mailbox #(transaction) mbx);
    this.mbx= mbx;
  endfunction
  
  task run();
    
   forever begin
     mbx.get(t3);
     $display("{[SCO]: DATA RECEIVED FROM MONITOR: Din: %0d, Dout:%0d, rd:%0d, wr:%0d, full:%0d, empty:%0d", t3.din, t3.dout, t3.rd, t3.wr, t3.full, t3.empty);
     
     if(t3.wr==1)begin
       if(t3.full==0) begin
       data.push_front(t3.din);
         $display("[SCO]: Data stored in queue: %0d", t3.din);
         $display("--------------------------------------"); 
       end
       else begin
         $display("[SCO]: FIFO is full");
       $display("--------------------------------------"); 
     end
     end
       
     else if(t3.rd==1) begin
         if(t3.empty==0) begin
            temp= data.pop_back();
           if(t3.dout== temp)
             $display("[SCO]: Data matched");
           else begin
             $display("[SCO]: Data mismatched");
           err++;
           end
         end
       else begin
         $display("FIFO is empty");
         $display ("--------------------");
     end
     end

     ->next;
   end
  endtask
endclass
                 
  class environment;
    virtual fifo_inf inf;
    generator gen;
    driver dvr;
    monitor mon;
    scoreboard sco;
    mailbox #(transaction) mbx_gen;
    mailbox #(transaction) mbx_mon;
    event next;
    event done;

    
    function new(virtual fifo_inf inf);
      mbx_gen= new();
      mbx_mon= new();
      gen= new(mbx_gen);
      dvr= new(mbx_gen);
      mon= new(mbx_mon);
      sco= new(mbx_mon);
      
      this.inf= inf;
      dvr.inf= inf;
      mon.inf= inf;
      
      gen.next=next;
      sco.next=next;
      
    endfunction
    
      
  task pre_test();
    dvr.reset();
  endtask
    
  task test();
      fork
        gen.run();
        dvr.run();
        mon.run();
        sco.run();
      join_any
  endtask
      
   task post_test();
      wait(gen.done.triggered);
      $display("---------------------------------------------");
    $display("Error Count :%0d", sco.err);
    $display("---------------------------------------------");
      $finish();
    endtask
   
    task run();
      pre_test();
      test();
      post_test();
    endtask
  endclass
  
  module tb;
    fifo_inf inf();
    fifo dut(inf.wr, inf.rd, inf.clk, inf.rst, inf.din, inf.dout, inf.full, inf.empty);
    environment env;
    
    initial begin
      inf.clk<=0;
    end
    
    always #10 inf.clk= ~inf.clk;
    
    initial begin
      env= new(inf);
      env.gen.count= 10;
      env.run();
    end
    
    initial begin
      $dumpfile("dump.vcd");
      $dumpvars;
    end
  endmodule
  