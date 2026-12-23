function hex = clr2hex(clr)
hex = reshape(dec2hex(clr(1:3),2).',1,[]);
end
