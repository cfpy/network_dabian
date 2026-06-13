function [ OUT_PAM4_Decoded_NRZ_data ] = PAM4_Decode_OSC( Input_PAM4_data )
% Copyright Lab XIAAN Mix-Analog, 2020. All Right Reserved.
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Function      : PAM4 -> NRZ 解码函数
% Author        : Fangxu Lv, Lab XI'AN Mix-Analog
% Created       : 2020/11/30 15:08
% Description   : 
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
Length_temp = length(Input_PAM4_data);
OUT_PAM4_Decoded_NRZ_data = zeros(2,Length_temp);
for ii =1:Length_temp
        temp = Input_PAM4_data(ii);
        % MSB 判断
        if(temp == 3)  %3
            MSB = 1;
            LSB = 1;
        else if (temp == 2)   %2
            MSB = 1;
            LSB = 0;
            else if (temp == 1) %1
                    MSB = 0;
                    LSB = 1;
                else  %0
                    MSB = 0;
                    LSB = 0;
                end
            end
        end
        OUT_PAM4_Decoded_NRZ_data(2,ii) = LSB;    
        OUT_PAM4_Decoded_NRZ_data(1,ii) = MSB; 
end
end

