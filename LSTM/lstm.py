import scipy.io as scio
import numpy as np
import torch
import torch.nn as nn
import sys

path = './GaN_2p4G_32p1dBm_100_307.mat'
matdata = scio.loadmat(path)
pa_input_real = matdata['pa_input'].real
pa_input_imag = matdata['pa_input'].imag
pa_output_real = matdata['pa_output'].real
pa_output_imag = matdata['pa_output'].imag

if(torch.cuda.device_count()==0):
    print("Unavailable GPU.")

depth = 16

x_data = np.zeros([30001-depth, depth, 2])
y_data = np.zeros([30001-depth, 2])
px_data = np.zeros([50001-depth, depth, 2])
py_data = np.zeros([50001-depth, 2])

for i in range(30001-depth):
    for j in range(depth):
        x_data[i][j][0] = pa_input_real[i+j][0]
        x_data[i][j][1] = pa_input_imag[i+j][0]
    y_data[i][0] = pa_output_real[i+depth-1][0]
    y_data[i][1] = pa_output_imag[i+depth-1][0]

for i in range(50001-depth):
    for j in range(depth):
        px_data[i][j][0] = pa_input_real[i+j+30000][0]
        px_data[i][j][1] = pa_input_imag[i+j+30000][0]
    py_data[i][0] = pa_output_real[i+30000+depth-1][0]
    py_data[i][1] = pa_output_imag[i+30000+depth-1][0]

class ComplexRNN(nn.Module):
    def __init__ (self, input_size, hidden_size, num_layers, output_size):
        super(ComplexRNN, self).__init__()
        self.rnn = nn.LSTM(input_size, hidden_size, num_layers, batch_first=True)
        self.fc = nn.Linear(hidden_size, output_size)

    def forward(self, x):
        out, _ = self.rnn(x)
        out = out[:, -1, :]
        out = self.fc(out)
        return out

model = ComplexRNN(input_size=2, hidden_size=40, num_layers=3, output_size=2)
host = torch.device("cpu")
device = torch.device("cuda:0" if torch.cuda.is_available() else "cpu")
model.to(device)

criterion = nn.MSELoss()
optimizer = torch.optim.Adam(model.parameters(), lr=0.001)

x_tensor = torch.tensor(x_data, dtype=torch.float32)
y_tensor = torch.tensor(y_data, dtype=torch.float32)
x_tensor_gpu = x_tensor.to('cuda:0')
y_tensor_gpu = y_tensor.to('cuda:0')

record = []
save_model_threshold = 1e-5
min_loss = 19728

num_epochs = 40000
for epoch in range(num_epochs):
    optimizer.zero_grad()
    outputs = model(x_tensor_gpu)
    loss = criterion(outputs, y_tensor_gpu)

    if(loss < save_model_threshold):
        save_model_threshold -= 1e-7
        torch.save(model, "./model.pth")
        print('Saved loss:', loss)

    if(loss < min_loss):
        min_loss = loss

    if(epoch%10 == 9):
        print(f'Epoch [{epoch+1}/{num_epochs}], Loss: {loss.item()}')
        record.append(loss.item())
        
#    if(loss.item()<0.000025):
#        break
    loss.backward()
    
    optimizer.step()

model.to(host)
px_tensor = torch.tensor(px_data, dtype=torch.float32)
py_tensor = torch.tensor(py_data, dtype=torch.float32)
prediction = model(px_tensor)
prediction_loss = criterion(prediction, py_tensor)
print(prediction, '\n\n', py_tensor, '\n\n', prediction_loss.item())

sys.stdout=open('record.txt','w')
print(record)
sys.stdout.close()
sys.stdout = sys.__stdout__


